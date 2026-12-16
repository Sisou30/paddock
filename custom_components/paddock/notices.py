"""The notifications of the home besides the alarm, told by Home Assistant itself (the apps may be closed).

Chosen on a screen (`.storage/paddock.notices`): which phones, which kinds (notices_model.py). Here: the entities
listened to while at least one phone is chosen, the timer of the gate, the quiet time of each camera.
"""

from __future__ import annotations

from collections.abc import Callable
from datetime import datetime, timedelta
from typing import Any

import voluptuous as vol

from homeassistant.components import websocket_api
from homeassistant.core import CALLBACK_TYPE, Event, HomeAssistant, callback
from homeassistant.helpers.event import async_track_point_in_utc_time, async_track_state_change_event
from homeassistant.helpers.storage import Store
from homeassistant.util import dt as dt_util

from .alarm_model import notify_targets
from .automations_model import Invalid
from .const import DOMAIN
from .notices_model import DEFAULTS, DOORBELL_QUIET_S, PERSON_QUIET_S, available, batteries, camera_name, clean, doorbell, gate, notice, person_sensors
from .push import async_tell, phones

STORAGE_VERSION = 1
GONE = ("unavailable", "unknown", "")


class Notices:
    """What the phones are told, apart from the alarm."""

    def __init__(self, hass: HomeAssistant, read_config: Callable[[], dict[str, Any]]) -> None:
        self.hass = hass
        self._read_config = read_config
        self._store: Store[dict[str, Any]] = Store(hass, STORAGE_VERSION, f"{DOMAIN}.notices")
        self.settings: dict[str, Any] = dict(DEFAULTS)
        self._config: dict[str, Any] = {}
        self._unlisten: list[CALLBACK_TYPE] = []
        self._gate_timer: CALLBACK_TYPE | None = None
        self._quiet_until: dict[str, datetime] = {}
        self._levels: dict[str, float | None] = {}

    async def async_start(self) -> None:
        data = await self._store.async_load() or {}
        self.settings = {**DEFAULTS, **data.get("settings", {})}
        await self._listen()

    @callback
    def async_stop(self) -> None:
        for cancel in self._unlisten:
            cancel()
        self._unlisten = []
        if self._gate_timer:
            self._gate_timer()
            self._gate_timer = None

    async def _read(self) -> dict[str, Any]:
        try:
            return await self.hass.async_add_executor_job(self._read_config)
        except Exception:  # noqa: BLE001 - a missing or broken paddock.yaml tells nothing
            return {}

    async def view(self) -> dict[str, Any]:
        return {"settings": self.settings, "kinds": available(await self._read()), "notifiers": phones(self.hass)}

    async def async_save(self, settings: Any) -> dict[str, Any]:
        self.settings = clean(settings)
        self._store.async_delay_save(lambda: {"settings": self.settings}, 1)
        await self._listen()
        return await self.view()

    async def async_test(self, targets: Any) -> None:
        config = await self._read()
        await async_tell(self.hass, notify_targets(targets), notice("test", config.get("locale")))

    # ---------- listening ----------

    def _wants(self, kind: str) -> bool:
        return bool(self.settings["phones"]) and kind in self.settings["kinds"]

    async def _listen(self) -> None:
        self.async_stop()
        self._config = config = await self._read()
        if (bell := doorbell(config)) and self._wants("doorbell"):
            self._unlisten.append(async_track_state_change_event(self.hass, [bell[0]], self._rang))
        if (sensors := person_sensors(config)) and self._wants("person"):
            self._unlisten.append(async_track_state_change_event(self.hass, [s[0] for s in sensors], self._seen))
        if (g := gate(config)) and self._wants("gate"):
            self._unlisten.append(async_track_state_change_event(self.hass, [g[0]], self._gate_changed))
            # open already (a restart): told when its time comes
            if (state := self.hass.states.get(g[0])) is not None and state.state == "open":
                self._plan_gate(state.last_changed)
        listed, _low = batteries(config)
        if listed and self._wants("battery"):
            self._levels = {b: _number(self.hass.states.get(b)) for b in listed}
            self._unlisten.append(async_track_state_change_event(self.hass, listed, self._battery_changed))

    def _tell(self, payload: dict[str, Any]) -> None:
        self.hass.async_create_task(async_tell(self.hass, list(self.settings["phones"]), payload))

    @callback
    def _rang(self, event: Event) -> None:
        old, new = event.data.get("old_state"), event.data.get("new_state")
        # an event entity's state is the time of the last ring: a new time is a new ring
        if old is None or new is None or new.state in GONE or old.state in GONE or new.state == old.state:
            return
        now = dt_util.utcnow()
        if (quiet := self._quiet_until.get("doorbell")) and quiet > now:
            return
        self._quiet_until["doorbell"] = now + timedelta(seconds=DOORBELL_QUIET_S)
        _event, camera = doorbell(self._config) or (None, None)
        self._tell(notice("doorbell", self._config.get("locale"), camera))

    @callback
    def _seen(self, event: Event) -> None:
        old, new = event.data.get("old_state"), event.data.get("new_state")
        if old is None or new is None or old.state != "off" or new.state != "on":
            return
        sensor = event.data["entity_id"]
        now = dt_util.utcnow()
        if (quiet := self._quiet_until.get(sensor)) and quiet > now:
            return
        self._quiet_until[sensor] = now + timedelta(seconds=PERSON_QUIET_S)
        _sensor, name, camera = next((s for s in person_sensors(self._config) if s[0] == sensor), (sensor, sensor, None))
        where = camera_name(self._config, camera) if camera else name
        self._tell(notice("person", self._config.get("locale"), camera, where=where))

    @callback
    def _gate_changed(self, event: Event) -> None:
        new = event.data.get("new_state")
        if new is not None and new.state == "open":
            old = event.data.get("old_state")
            if old is None or old.state != "open":
                self._plan_gate(new.last_changed)
            return
        if self._gate_timer:
            self._gate_timer()
            self._gate_timer = None

    def _plan_gate(self, since: datetime) -> None:
        g = gate(self._config)
        if g is None:
            return
        if self._gate_timer:
            self._gate_timer()
        when = max(since + timedelta(minutes=g[2]), dt_util.utcnow() + timedelta(seconds=1))
        self._gate_timer = async_track_point_in_utc_time(self.hass, self._gate_due, when)

    @callback
    def _gate_due(self, _now: datetime) -> None:
        self._gate_timer = None
        g = gate(self._config)
        state = self.hass.states.get(g[0]) if g else None
        if g is None or state is None or state.state != "open":
            return
        minutes = max(g[2], int((dt_util.utcnow() - state.last_changed).total_seconds() // 60))
        self._tell(notice("gate", self._config.get("locale"), gate=g[1], n=minutes))

    @callback
    def _battery_changed(self, event: Event) -> None:
        sensor = event.data["entity_id"]
        new = event.data.get("new_state")
        level = _number(new)
        before = self._levels.get(sensor)
        if level is None:
            return
        self._levels[sensor] = level
        _listed, low = batteries(self._config)
        # told once, when it goes under: not again at each reading, nor at each restart
        if level < low and (before is None or before >= low):
            name = str(new.attributes.get("friendly_name") or sensor) if new is not None else sensor
            self._tell(notice("battery", self._config.get("locale"), name=name.removesuffix(" Batterie").removesuffix(" Battery"), n=round(level)))


def _number(state: Any) -> float | None:
    try:
        return float(state.state) if state is not None else None
    except (TypeError, ValueError):
        return None


# ---------- websocket commands ----------


def _notices(hass: HomeAssistant) -> Notices:
    return hass.data[DOMAIN]["notices"]


@websocket_api.websocket_command({vol.Required("type"): "paddock/notices/get"})
@websocket_api.async_response
async def ws_get(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    """The settings, what this home can tell, and the phones that can be told."""
    connection.send_result(msg["id"], await _notices(hass).view())


@websocket_api.websocket_command({vol.Required("type"): "paddock/notices/save", vol.Required("settings"): dict})
@websocket_api.async_response
async def ws_save(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        connection.send_result(msg["id"], await _notices(hass).async_save(msg["settings"]))
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_notices", str(err))


@websocket_api.websocket_command({vol.Required("type"): "paddock/notices/test", vol.Required("phones"): list})
@websocket_api.async_response
async def ws_test(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _notices(hass).async_test(msg["phones"])
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_notices", str(err))
        return
    connection.send_result(msg["id"])


@callback
def async_register_notices_commands(hass: HomeAssistant) -> None:
    for command in (ws_get, ws_save, ws_test):
        websocket_api.async_register_command(hass, command)
