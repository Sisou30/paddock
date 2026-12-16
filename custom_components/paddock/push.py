"""The iPhones of the Paddock app, told through the Paddock push relay (no Home Assistant app needed).

Each phone registers itself here from the app: a name, what the relay gave it (`device`, `key`: whoever has
both can push to it) and its own encryption key (`secret`, AES-256). Every notification is encrypted with that
key before it leaves Home Assistant: the relay, and Apple, only ever carry an opaque blob, decrypted on the phone.
Kept in `.storage/paddock.push`. A phone whose app was removed is forgotten when the relay says so.

To the alarm, such a phone is one more of the phones it can tell: `paddock_<id>` next to `mobile_app_…`.
"""

from __future__ import annotations

import base64
from collections.abc import Callable
import json
import logging
import os
import re
import secrets as random
from typing import Any

from cryptography.hazmat.primitives.ciphers.aead import AESGCM
import voluptuous as vol

from homeassistant.components import websocket_api
from homeassistant.core import HomeAssistant, callback
from homeassistant.helpers.aiohttp_client import async_get_clientsession
from homeassistant.helpers.storage import Store
from homeassistant.util import dt as dt_util

from .const import DOMAIN

_LOGGER = logging.getLogger(__name__)
STORAGE_VERSION = 1
RELAY = os.environ.get("PADDOCK_PUSH_RELAY", "https://push.pad.how")
PREFIX = "paddock_"
MAX_PHONES = 20
# what the relay hands out, and what a phone makes: shapes only, nothing else gets in
DEVICE = re.compile(r"^[ps]\.[0-9a-f]{64,200}$")
KEY = re.compile(r"^[A-Za-z0-9_-]{20,100}$")
ID = re.compile(r"^[0-9a-f]{12}$")
MAX_TEXT = 400


class Invalid(Exception):
    """A request the phones refuse; the message is a short code for the interface."""


def seal(secret: str, message: dict[str, Any]) -> str:
    """The notification for one phone: AES-256-GCM with its key, nonce first (CryptoKit's `combined`), base64."""
    key = base64.b64decode(secret)
    nonce = os.urandom(12)
    data = json.dumps(message, ensure_ascii=False, separators=(",", ":")).encode()
    return base64.b64encode(nonce + AESGCM(key).encrypt(nonce, data, None)).decode()


def message(payload: dict[str, Any]) -> tuple[dict[str, Any], bool, str | None]:
    """A `notify.mobile_app_…` call turned into what a Paddock phone reads: texts, data, how urgent, its slot."""
    data = payload.get("data") or {}
    level = (data.get("push") or {}).get("interruption-level")
    tag = data.get("tag") if isinstance(data.get("tag"), str) and re.match(r"^[a-z0-9-]{1,64}$", data["tag"]) else None
    sealed: dict[str, Any] = {
        "t": str(payload.get("title") or "Paddock")[:MAX_TEXT],
        "b": str(payload.get("message") or "")[:MAX_TEXT],
    }
    if tag:
        sealed["tag"] = tag
    if isinstance(data.get("camera"), str):
        sealed["camera"] = data["camera"]
    return sealed, level == "time-sensitive", tag


class Push:
    """The registered phones, and the way to them."""

    def __init__(self, hass: HomeAssistant) -> None:
        self.hass = hass
        self._store: Store[dict[str, Any]] = Store(hass, STORAGE_VERSION, f"{DOMAIN}.push")
        self.phones: list[dict[str, Any]] = []
        self._listeners: set[Callable[[], None]] = set()

    async def async_start(self) -> None:
        self.phones = list((await self._store.async_load() or {}).get("phones", []))

    def notifiers(self) -> list[dict[str, str]]:
        """The phones, as the alarm lists them (never their keys)."""
        return [{"service": PREFIX + p["id"], "name": p["name"]} for p in self.phones]

    def has(self, service: str) -> bool:
        return any(PREFIX + p["id"] == service for p in self.phones)

    @callback
    def async_listen(self, listener: Callable[[], None]) -> Callable[[], None]:
        self._listeners.add(listener)
        return lambda: self._listeners.discard(listener)

    def _changed(self) -> None:
        self._store.async_delay_save(lambda: {"phones": self.phones}, 1)
        for listener in list(self._listeners):
            listener()

    async def async_register(self, phone_id: Any, name: Any, device: Any, key: Any, secret: Any, user_id: str | None) -> str:
        """A phone of the app, new or again (its id, or the same relay device, finds it). Returns its id."""
        if not isinstance(device, str) or not DEVICE.match(device) or not isinstance(key, str) or not KEY.match(key):
            raise Invalid("device")
        try:
            if not isinstance(secret, str) or len(base64.b64decode(secret, validate=True)) != 32:
                raise Invalid("secret")
        except ValueError as err:
            raise Invalid("secret") from err
        label = (str(name or "").strip() or "iPhone")[:60]
        found = next((p for p in self.phones if (isinstance(phone_id, str) and p["id"] == phone_id) or p["device"] == device), None)
        if found is None:
            if len(self.phones) >= MAX_PHONES:
                raise Invalid("full")
            found = {"id": random.token_hex(6), "added": dt_util.utcnow().isoformat()}
            self.phones.append(found)
        found.update(name=label, device=device, key=key, secret=secret, user=user_id)
        # one phone, one entry: a token that moved leaves no stale copy behind
        self.phones = [p for p in self.phones if p is found or p["device"] != device]
        self._changed()
        return found["id"]

    async def async_forget(self, phone_id: Any) -> None:
        before = len(self.phones)
        self.phones = [p for p in self.phones if p["id"] != phone_id]
        if len(self.phones) != before:
            self._changed()

    async def async_send(self, service: str, payload: dict[str, Any]) -> None:
        """One `notify`-shaped payload to one phone (`paddock_<id>`). A phone gone is forgotten."""
        phone = next((p for p in self.phones if PREFIX + p["id"] == service), None)
        if phone is None:
            return
        if payload.get("message") == "clear_notification":
            # nothing to take back through Apple: the next alert of the same tag replaces it
            return
        sealed, urgent, tag = message(payload)
        body = {"device": phone["device"], "key": phone["key"], "p": seal(phone["secret"], sealed), "urgent": urgent}
        if tag:
            body["collapse"] = tag
        session = async_get_clientsession(self.hass)
        async with session.post(f"{RELAY}/v1/send", json=body, timeout=15) as answer:
            result = await answer.json(content_type=None)
        if isinstance(result, dict) and result.get("gone"):
            _LOGGER.info("Paddock phone %s is gone (%s): forgotten", phone["name"], result.get("reason"))
            await self.async_forget(phone["id"])
        elif not (isinstance(result, dict) and result.get("ok")):
            _LOGGER.warning("The push relay did not take the notification for %s: %s", phone["name"], result)


# ---------- telling phones (the alarm, the other notifications) ----------


def phones(hass: HomeAssistant) -> list[dict[str, str]]:
    """Every phone that can be told: the Paddock app's iPhones, then the Home Assistant app's phones."""
    from .alarm_model import notifier_name  # noqa: PLC0415 - alarm_model imports nothing of this module, but keeps it light

    services = hass.services.async_services().get("notify", {})
    companion = [{"service": s, "name": notifier_name(s)} for s in sorted(services) if s.startswith("mobile_app_")]
    push = hass.data.get(DOMAIN, {}).get("push")
    return [*(push.notifiers() if push else []), *companion]


# a home that runs wild (an automation in a loop, a sensor that flickers) tells each phone this much at most;
# the alarm always gets through
PER_PHONE_HOUR = 30


def _over_limit(hass: HomeAssistant, service: str, payload: dict[str, Any]) -> bool:
    if (payload.get("data") or {}).get("tag") == "paddock-alarm":
        return False
    sent: dict[str, list[float]] = hass.data.setdefault(DOMAIN, {}).setdefault("sent", {})
    now = dt_util.utcnow().timestamp()
    times = [t for t in sent.get(service, []) if now - t < 3600]
    if len(times) >= PER_PHONE_HOUR:
        sent[service] = times
        return True
    sent[service] = [*times, now]
    return False


async def async_tell(hass: HomeAssistant, services: list[str], payload: dict[str, Any]) -> None:
    """One notification to each phone chosen; one that does not answer never stops the others."""
    push = hass.data.get(DOMAIN, {}).get("push")
    for service in services:
        if _over_limit(hass, service, payload):
            _LOGGER.warning("Paddock told %s %s times in the last hour: not more until it calms down", service, PER_PHONE_HOUR)
            continue
        try:
            if push is not None and push.has(service):
                await push.async_send(service, payload)
            elif hass.services.has_service("notify", service):
                await hass.services.async_call("notify", service, payload, blocking=False)
        except Exception as err:  # noqa: BLE001
            _LOGGER.warning("Paddock could not tell %s: %s", service, err)


# ---------- websocket commands ----------


def _push(hass: HomeAssistant) -> Push:
    return hass.data[DOMAIN]["push"]


@websocket_api.websocket_command(
    {
        vol.Required("type"): "paddock/push/register",
        vol.Optional("phone"): vol.Any(str, None),
        vol.Required("name"): str,
        vol.Required("device"): str,
        vol.Required("key"): str,
        vol.Required("secret"): str,
    }
)
@websocket_api.async_response
async def ws_register(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    """The app of this phone: register it (again). Returns its id."""
    user = connection.user
    # several iPhones are all called "iPhone": the account signed in on it tells them apart
    name = f"{msg['name']} · {user.name}" if user and user.name and user.name not in msg["name"] else msg["name"]
    try:
        phone_id = await _push(hass).async_register(
            msg.get("phone"), name, msg["device"], msg["key"], msg["secret"], connection.user.id if connection.user else None
        )
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_push", str(err))
        return
    connection.send_result(msg["id"], {"id": phone_id})


@websocket_api.websocket_command({vol.Required("type"): "paddock/push/forget", vol.Required("phone"): str})
@websocket_api.async_response
async def ws_forget(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    if not ID.match(msg["phone"]):
        connection.send_error(msg["id"], "invalid_push", "phone")
        return
    await _push(hass).async_forget(msg["phone"])
    connection.send_result(msg["id"])


@callback
def async_register_push_commands(hass: HomeAssistant) -> None:
    for command in (ws_register, ws_forget):
        websocket_api.async_register_command(hass, command)
