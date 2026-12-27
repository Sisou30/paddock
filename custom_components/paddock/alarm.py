"""The alarm inside Home Assistant: storage, sensors, delays, and the websocket commands of the interface.

The rules are in alarm_model.py. Here: what is kept (`.storage/paddock.alarm`), the sensors listened to
while it is armed, the one timer of the state that will end, and an event (`paddock_alarm`) fired at each
change of state, so that Home Assistant's own automations can follow. The phones chosen in the settings
(`notify.mobile_app_…` of the Home Assistant app, or iPhones of the Paddock app: push.py) are told what needs someone: a detection, the alarm, arming by itself.
"""

from __future__ import annotations

import asyncio
from collections.abc import Callable
from datetime import datetime
import logging
from typing import Any

import voluptuous as vol

from homeassistant.components import websocket_api
from homeassistant.core import CALLBACK_TYPE, Event, HomeAssistant, callback
from homeassistant.helpers.event import async_track_point_in_utc_time, async_track_state_change_event
from homeassistant.helpers.storage import Store
from homeassistant.util import dt as dt_util

from .alarm_model import (
    DEFAULTS,
    advance,
    left_open,
    may_arm,
    whereabouts,
    arm,
    check_code,
    clean,
    clear,
    notification,
    notify_targets,
    arrival_disarms,
    detect,
    disarmed,
    hash_code,
    locked_until,
    logged,
    valid_code,
)
from .automations_model import Invalid, allowed_sensors, enabled, people, sensor_event
from .const import DOMAIN
from .push import async_tell, phones

_LOGGER = logging.getLogger(__name__)
STORAGE_VERSION = 1
EVENT_ALARM = "paddock_alarm"


# where the state is published for the iPhone widgets
STATE_ENTITY = "paddock.alarm"

class Alarm:
    """The alarm of the home."""

    def __init__(self, hass: HomeAssistant, read_config: Callable[[], dict[str, Any]]) -> None:
        self.hass = hass
        self._read_config = read_config
        self._store: Store[dict[str, Any]] = Store(hass, STORAGE_VERSION, f"{DOMAIN}.alarm")
        self.settings: dict[str, Any] = dict(DEFAULTS)
        self.state: dict[str, Any] = disarmed(dt_util.utcnow())
        self.log: list[dict[str, Any]] = []
        self._code: dict[str, str] | None = None
        self._tries = 0
        self._last_wrong: datetime | None = None
        # one code at a time: the lock check, the hash and the counter must not interleave
        self._code_lock = asyncio.Lock()
        self._listeners: set[Callable[[dict[str, Any]], None]] = set()
        self._unlisten: list[CALLBACK_TYPE] = []
        self._timer: CALLBACK_TYPE | None = None
        self._sensor_state: dict[str, str] = {}
        self._people: list[str] = []
        # someone was inside the zone at the last look: leaving it is what arms the alarm
        self._someone_inside = False
        # the people placed inside with certainty (accuracy included): the first to arrive disarms
        self._here: set[str] = set()
        # armed by itself (everyone had left): the first arrival disarms it; one armed at the keypad keeps asking
        self._armed_by_itself = False

    async def async_start(self) -> None:
        data = await self._store.async_load() or {}
        self.settings = {**DEFAULTS, **data.get("settings", {})}
        self.state = data.get("state") or disarmed(dt_util.utcnow())
        self.log = list(data.get("log", []))
        self._code = data.get("code")
        self._armed_by_itself = bool(data.get("armed_by_itself", False))
        self._tries = int(data.get("tries", 0))
        last_wrong = data.get("last_wrong")
        self._last_wrong = datetime.fromisoformat(last_wrong) if last_wrong else None
        await self._listen()
        # what ran out while Home Assistant was stopped
        self._advance()
        self._publish()

    @callback
    def async_stop(self) -> None:
        for cancel in self._unlisten:
            cancel()
        self._unlisten = []
        if self._timer:
            self._timer()
            self._timer = None

    async def _config(self) -> dict[str, Any]:
        """paddock.yaml as it is now; a missing or broken file names no sensor."""
        try:
            return await self.hass.async_add_executor_job(self._read_config)
        except Exception:  # noqa: BLE001
            return {}

    # ---------- what the interface sees ----------

    def view(self) -> dict[str, Any]:
        """Everything a screen shows. Never the code, only whether there is one."""
        locked = locked_until(self._tries, self._last_wrong)
        return {
            "settings": self.settings,
            "has_code": self._code is not None,
            "state": self.state,
            "log": self.log,
            "locked_until": locked.isoformat() if locked and locked > dt_util.utcnow() else None,
            "notifiers": self.notifiers(),
        }

    def notifiers(self) -> list[dict[str, str]]:
        """The phones that can be told: the Paddock app's iPhones, the Home Assistant app's phones."""
        return phones(self.hass)

    # ---------- the phones ----------

    @callback
    def _notify_armed(self) -> None:
        """It armed by itself: says so, and names the doors and windows left open."""
        classes: dict[str, str] = {}
        names: dict[str, str] = {}
        for entity in self._sensor_state:
            if (state := self.hass.states.get(entity)) is not None:
                classes[entity] = str(state.attributes.get("device_class") or "")
                names[entity] = str(state.attributes.get("friendly_name") or entity)
        opened = [names[entity] for entity in left_open(self._sensor_state, classes) if entity in names]
        self._notify("auto_open" if opened else "auto", text=", ".join(opened))

    def _notify(self, what: str, sensor: str | None = None, targets: list[str] | None = None, text: str = "") -> None:
        """Tells the chosen phones, without waiting: a phone that does not answer never holds the alarm up."""
        chosen = targets if targets is not None else self.settings.get("notify", [])
        if not chosen:
            return
        self.hass.async_create_task(self._send(what, sensor, chosen, text))

    async def _send(self, what: str, sensor: str | None, targets: list[str], text: str = "") -> None:
        config = await self._config()
        name = text
        if sensor and (state := self.hass.states.get(sensor)) is not None:
            name = str(state.attributes.get("friendly_name") or sensor)
        seconds = int(self.settings["entry"]) if what == "pending" else 0
        payload = clear() if what == "clear" else notification(what, config.get("locale"), name, seconds, bool(self.settings["silent"]))
        await async_tell(self.hass, targets, payload)

    async def async_test_notify(self, targets: Any) -> None:
        """A test message to phones chosen on a screen, before saving them."""
        self._notify("test", targets=notify_targets(targets))

    @callback
    def async_refresh(self) -> None:
        """Something the screens show changed outside the alarm (the phones it can tell)."""
        view = self.view()
        for listener in list(self._listeners):
            listener(view)

    @callback
    def async_listen(self, listener: Callable[[dict[str, Any]], None]) -> CALLBACK_TYPE:
        self._listeners.add(listener)
        return lambda: self._listeners.discard(listener)

    # ---------- what the interface asks ----------

    async def async_save(self, settings: Any) -> dict[str, Any]:
        """New settings. Only while disarmed: an armed alarm is not emptied of its sensors from a screen."""
        config = await self._config()
        if not enabled(config):
            raise Invalid("disabled")
        if self.state["state"] != "disarmed":
            raise Invalid("armed")
        self.settings = clean(settings, allowed_sensors(config))
        await self._listen()
        self._changed()
        return self.view()

    async def async_arm(self, auto: bool = False) -> None:
        config = await self._config()
        if not enabled(config):
            raise Invalid("disabled")
        if self.state["state"] != "disarmed":
            return
        if not set(self.settings["sensors"]) & allowed_sensors(config):
            # nothing could set it off
            raise Invalid("sensors")
        await self._listen()
        now = dt_util.utcnow()
        if auto:
            self.log = logged(self.log, "auto", now)
            self._notify_armed()
        self._armed_by_itself = auto
        self._enter(arm(self.settings, now))

    async def async_disarm(self, code: Any) -> None:
        await self._ask(code)
        if self.state["state"] != "disarmed":
            self._enter(disarmed(dt_util.utcnow()))

    async def async_set_code(self, code: Any, current: Any) -> None:
        """A new code, or none (`code` empty). The one in place is asked first."""
        await self._ask(current)
        if code in (None, ""):
            self._code = None
        elif valid_code(code):
            self._code = await self.hass.async_add_executor_job(hash_code, code)
        else:
            raise Invalid("format")
        self._changed()

    async def _ask(self, code: Any) -> None:
        """Raises Invalid when the code is wrong, or when too many wrong ones were just typed."""
        async with self._code_lock:
            now = dt_util.utcnow()
            locked = locked_until(self._tries, self._last_wrong)
            if locked and locked > now:
                raise Invalid("locked")
            if await self.hass.async_add_executor_job(check_code, code, self._code):
                if self._tries:
                    self._tries = 0
                    self._last_wrong = None
                    self._changed()
                return
            # once the lock is over, one more wrong code locks again
            self._tries += 1
            self._last_wrong = now
            self.log = logged(self.log, "wrong_code", now)
            self._changed()
            raise Invalid("code")

    # ---------- running ----------

    async def _listen(self) -> None:
        """Listen to the chosen sensors still named in paddock.yaml, and to people when it arms by itself."""
        for cancel in self._unlisten:
            cancel()
        self._unlisten = []
        config = await self._config()
        listened = sorted(set(self.settings["sensors"]) & allowed_sensors(config)) if enabled(config) else []
        self._sensor_state = {
            entity: state.state for entity in listened if (state := self.hass.states.get(entity)) is not None and state.state in ("on", "off")
        }
        if listened:
            self._unlisten.append(async_track_state_change_event(self.hass, listened, self._sensor_changed))
        self._people = people(config) if enabled(config) and self.settings["auto_arm"] else []
        self._someone_inside = "inside" in self.places()
        self._here = self._certainly_inside()
        if self._people:
            # the people, and the zone itself (moved or resized on the map)
            self._unlisten.append(async_track_state_change_event(self.hass, [*self._people, self.settings["zone"]], self._presence_changed))

    def places(self, strict: bool = False) -> list[str]:
        """Where each person of paddock.yaml is with respect to the zone (inside, outside, unknown).

        `strict`: inside only when certain (the GPS accuracy included), for disarming; see `whereabouts`."""
        def plain(state: Any) -> dict[str, Any] | None:
            return None if state is None else {"entity_id": state.entity_id, "state": state.state, "attributes": dict(state.attributes)}

        zones = [plain(z) for z in self.hass.states.async_all("zone")]
        zone = plain(self.hass.states.get(self.settings["zone"]))
        return [whereabouts(plain(self.hass.states.get(entity)), zone, zones, strict) for entity in self._people]

    def _certainly_inside(self) -> set[str]:
        return {entity for entity, where in zip(self._people, self.places(strict=True)) if where == "inside"}

    @callback
    def _presence_changed(self, _event: Event) -> None:
        before, places = self._someone_inside, self.places()
        self._someone_inside = "inside" in places
        was_here, self._here = self._here, self._certainly_inside()
        if self.settings["auto_disarm"] and arrival_disarms(self.state, self._armed_by_itself, bool(was_here), bool(self._here)):
            # the one who came in: the first of paddock.yaml's people placed inside
            who = next(entity for entity in self._people if entity in self._here)
            now = dt_util.utcnow()
            self.log = logged(self.log, "auto_disarm", now, who)
            self._enter(disarmed(now))
            # after the state change: it clears the phones' alert, and this is the news that replaces it
            self._notify("auto_disarm", who)
            return
        # only a departure counts: the last one placed inside has just left
        if not before or self._someone_inside or self.state["state"] != "disarmed":
            return
        if (why := may_arm(places, self.settings["ignore_untracked"])) is None:
            self.hass.async_create_task(self._arm_by_itself())
        elif why == "unknown":
            self.log = logged(self.log, "auto_blocked", dt_util.utcnow())
            self._notify("auto_blocked")
            self._changed()

    async def _arm_by_itself(self) -> None:
        try:
            await self.async_arm(auto=True)
        except Invalid as err:
            _LOGGER.info("The alarm did not arm by itself: %s", err)

    @callback
    def _sensor_changed(self, event: Event) -> None:
        entity = event.data["entity_id"]
        new = event.data.get("new_state")
        now_state = new.state if new is not None else None
        # compared with its last real state: a sensor that stops answering and comes back has detected nothing
        happened = sensor_event(self._sensor_state.get(entity), now_state)
        if now_state in ("on", "off"):
            self._sensor_state[entity] = now_state
        if happened != "on":
            return
        now = dt_util.utcnow()
        self._advance()
        after = detect(self.state, self.settings, entity, now)
        if after is not None:
            self._enter(after)

    @callback
    def _advance(self) -> None:
        """Go through the states whose time has come, then wait for the next one."""
        for step in advance(self.state, self.settings, dt_util.utcnow()):
            self._enter(step, plan=False)
        self._plan()

    @callback
    def _enter(self, state: dict[str, Any], plan: bool = True) -> None:
        before = self.state["state"]
        self.state = state
        if state["state"] == "disarmed":
            self._armed_by_itself = False
        at = datetime.fromisoformat(state["since"])
        # an alarm that is over reads "ended" in the history: "armed" alone would hide that it had gone off
        what = "ended" if before == "triggered" and state["state"] == "armed" else state["state"]
        self.log = logged(self.log, what, at, state.get("sensor"))
        self.hass.bus.async_fire(
            EVENT_ALARM,
            {"state": state["state"], "before": before, "sensor": state.get("sensor"), "silent": self.settings["silent"]},
        )
        if state["state"] in ("pending", "triggered"):
            self._notify(state["state"], state.get("sensor"))
        elif state["state"] == "disarmed" and before in ("pending", "triggered"):
            # over: the alert leaves the phones
            self._notify("clear")
        if plan:
            self._plan()
        self._changed()

    @callback
    def _plan(self) -> None:
        if self._timer:
            self._timer()
            self._timer = None
        if "until" in self.state:
            self._timer = async_track_point_in_utc_time(self.hass, self._due, datetime.fromisoformat(self.state["until"]))

    @callback
    def _due(self, _now: datetime) -> None:
        self._timer = None
        self._advance()

    @callback
    def _saved(self) -> dict[str, Any]:
        """What is kept on disk: the code only as a hash, and the wrong tries, so that a restart keeps a lock."""
        return {
            "settings": self.settings,
            "code": self._code,
            "state": self.state,
            "log": self.log,
            "tries": self._tries,
            "last_wrong": self._last_wrong.isoformat() if self._last_wrong else None,
            "armed_by_itself": self._armed_by_itself,
        }

    @callback
    def _publish(self) -> None:
        """Its state as a state of Home Assistant, for what reads states only (the iPhone widgets). Read, never obeyed:
        writing it changes nothing. Without a sensor there is no alarm to speak of."""
        if self.settings.get("sensors"):
            self.hass.states.async_set(STATE_ENTITY, self.state["state"], {"friendly_name": "Paddock alarm"})
        else:
            self.hass.states.async_remove(STATE_ENTITY)

    @callback
    def _changed(self) -> None:
        self._store.async_delay_save(self._saved, 1)
        self._publish()
        view = self.view()
        for listener in list(self._listeners):
            listener(view)


# ---------- websocket commands (any signed-in user: see the security page of the documentation) ----------


def _alarm(hass: HomeAssistant) -> Alarm:
    return hass.data[DOMAIN]["alarm"]


@websocket_api.websocket_command({vol.Required("type"): "paddock/alarm/subscribe"})
@callback
def ws_subscribe(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    """The alarm now, then again after every change."""

    @callback
    def forward(view: dict[str, Any]) -> None:
        connection.send_message(websocket_api.event_message(msg["id"], view))

    connection.subscriptions[msg["id"]] = _alarm(hass).async_listen(forward)
    connection.send_result(msg["id"])
    forward(_alarm(hass).view())


@websocket_api.websocket_command({vol.Required("type"): "paddock/alarm/save", vol.Required("settings"): dict})
@websocket_api.async_response
async def ws_save(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        connection.send_result(msg["id"], await _alarm(hass).async_save(msg["settings"]))
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_alarm", str(err))


@websocket_api.websocket_command({vol.Required("type"): "paddock/alarm/arm"})
@websocket_api.async_response
async def ws_arm(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _alarm(hass).async_arm()
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_alarm", str(err))
        return
    connection.send_result(msg["id"])


@websocket_api.websocket_command({vol.Required("type"): "paddock/alarm/disarm", vol.Optional("code"): vol.Any(str, None)})
@websocket_api.async_response
async def ws_disarm(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _alarm(hass).async_disarm(msg.get("code"))
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_alarm", str(err))
        return
    connection.send_result(msg["id"])


@websocket_api.websocket_command(
    {vol.Required("type"): "paddock/alarm/set_code", vol.Optional("code"): vol.Any(str, None), vol.Optional("current"): vol.Any(str, None)}
)
@websocket_api.async_response
async def ws_set_code(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _alarm(hass).async_set_code(msg.get("code"), msg.get("current"))
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_alarm", str(err))
        return
    connection.send_result(msg["id"])


@websocket_api.websocket_command({vol.Required("type"): "paddock/alarm/test_notify", vol.Required("notify"): list})
@websocket_api.async_response
async def ws_test_notify(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _alarm(hass).async_test_notify(msg["notify"])
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_alarm", str(err))
        return
    connection.send_result(msg["id"])


@callback
def async_register_alarm_commands(hass: HomeAssistant) -> None:
    for command in (ws_subscribe, ws_save, ws_arm, ws_disarm, ws_set_code, ws_test_notify):
        websocket_api.async_register_command(hass, command)
