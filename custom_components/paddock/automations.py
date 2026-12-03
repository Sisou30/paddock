"""Automations: kept in Home Assistant, run by Home Assistant, edited from the Paddock interface.

They live in this integration (not as Home Assistant automations) so that a wall tablet signed in
without administrator rights can create them, and so that they only ever touch the devices of paddock.yaml.
The rules are in automations_model.py; this file is the plumbing: storage, timers, websocket commands.
"""

from __future__ import annotations

from collections.abc import Callable
from datetime import timedelta
import logging
from typing import Any

import voluptuous as vol

from homeassistant.components import websocket_api
from homeassistant.core import CALLBACK_TYPE, Event, HomeAssistant, callback
from homeassistant.helpers.event import (
    async_call_later,
    async_track_state_change_event,
    async_track_sunrise,
    async_track_sunset,
    async_track_time_change,
)
from homeassistant.helpers.storage import Store
from homeassistant.helpers.sun import is_up
from homeassistant.util import dt as dt_util

from .automations_model import (
    Invalid,
    allowed_entities,
    allowed_sensors,
    clean,
    conditions_met,
    enabled,
    people,
    presence_event,
    runs_on,
    sensor_event,
    delays,
    running_actions,
    service_calls,
    started_since,
    watched_entities,
)
from .const import DOMAIN

_LOGGER = logging.getLogger(__name__)
STORAGE_VERSION = 1


class Automations:
    """The automations of the home and their timers."""

    def __init__(self, hass: HomeAssistant, read_config: Callable[[], dict[str, Any]]) -> None:
        self.hass = hass
        self._read_config = read_config
        self._store: Store[dict[str, Any]] = Store(hass, STORAGE_VERSION, f"{DOMAIN}.automations")
        self.items: list[dict[str, Any]] = []
        self._timers: list[CALLBACK_TYPE] = []
        # the switching-off that waits ("off after 5 min") for each automation: a new run replaces it,
        # saving, pausing or deleting the automation does not cancel it; only stopping Paddock does
        self._delays: dict[str, CALLBACK_TYPE] = {}
        self._listeners: set[Callable[[list[dict[str, Any]]], None]] = set()
        self._people: list[str] = []
        self._home = 0
        # sensors that start an automation: their last real state (on / off), and the delays that are running
        self._sensor_state: dict[str, str] = {}
        self._pending: dict[str, CALLBACK_TYPE] = {}

    async def async_start(self) -> None:
        data = await self._store.async_load()
        self.items = list((data or {}).get("items", []))
        await self._schedule()

    @callback
    def _unschedule(self) -> None:
        """Stops the triggers and the sensor delays. The switchings-off that wait are kept."""
        for cancel in [*self._timers, *self._pending.values()]:
            cancel()
        self._timers = []
        self._pending = {}

    @callback
    def async_stop(self) -> None:
        """Paddock stops (unload): nothing runs any more, the switchings-off that wait included."""
        self._unschedule()
        for cancel in self._delays.values():
            cancel()
        self._delays = {}

    @callback
    def _cancel_delay(self, identifier: str) -> None:
        cancel = self._delays.pop(identifier, None)
        if cancel is not None:
            cancel()

    async def _config(self) -> dict[str, Any]:
        """paddock.yaml as it is now; no settings (or a broken file) means nothing is allowed."""
        try:
            return await self.hass.async_add_executor_job(self._read_config)
        except Exception:  # noqa: BLE001 - missing or invalid file: automations simply do nothing
            return {}

    # ---------- what the interface asks ----------

    async def async_save(self, item: Any) -> dict[str, Any]:
        if not enabled(await self._config()):
            raise Invalid("disabled")
        if isinstance(item, dict) and "offAfter" not in item:
            # an interface that does not send the turn-off delay (sends null for "never"): the stored one stays
            known = next((i for i in self.items if i["id"] == item.get("id")), None)
            if known and "offAfter" in known:
                item = {**item, "offAfter": known["offAfter"]}
        if isinstance(item, dict) and "conditions" not in item:
            # an interface from before conditions existed (an app not yet updated, a page still cached)
            # pauses or renames an automation without knowing about them: they stay
            known = next((i for i in self.items if i["id"] == item.get("id")), None)
            if known and "conditions" in known:
                item = {**item, "conditions": known["conditions"], "match": known.get("match")}
        config = await self._config()
        cleaned = clean(item, allowed_entities(config), allowed_sensors(config))
        previous = next((i for i in self.items if i["id"] == cleaned["id"]), None)
        if previous and "last_run" in previous:
            cleaned["last_run"] = previous["last_run"]
        self.items = [i for i in self.items if i["id"] != cleaned["id"]] + [cleaned]
        await self._changed(reschedule=True)
        return cleaned

    async def async_delete(self, identifier: str) -> None:
        self.items = [i for i in self.items if i["id"] != identifier]
        await self._changed(reschedule=True)

    async def async_run(self, identifier: str) -> bool:
        """False when there is no such automation. Raises Invalid when the automations are turned off."""
        item = next((i for i in self.items if i["id"] == identifier), None)
        if item is None:
            return False
        if not enabled(await self._config()):
            raise Invalid("disabled")
        await self._run(item)
        return True

    @callback
    def async_listen(self, listener: Callable[[list[dict[str, Any]]], None]) -> CALLBACK_TYPE:
        self._listeners.add(listener)
        return lambda: self._listeners.discard(listener)

    # ---------- running ----------

    async def _run(self, item: dict[str, Any], reverse: bool = False) -> None:
        allowed = allowed_entities(await self._config())
        actions = running_actions(item)
        await self._call(item, service_calls(actions, allowed, reverse))
        # the actions that wait: the lights go off a few minutes later (not at the end of a range)
        if not reverse:
            # a run restarts the wait: the switching-off of the previous run would turn the light off too early.
            # An automation has one turn-off delay (offAfter), so one pending switching-off at most.
            self._cancel_delay(item["id"])
            for minutes in delays(actions):
                self._delays[item["id"]] = async_call_later(self.hass, minutes * 60, self._later(item, minutes))
        if not reverse:
            item["last_run"] = dt_util.utcnow().isoformat()
        await self._changed(reschedule=False)

    @callback
    def _later(self, item: dict[str, Any], minutes: int) -> Callable[[Any], None]:
        @callback
        def fire(_now: Any) -> None:
            # what it started is switched off even if the automation was changed, paused or deleted meanwhile
            self._delays.pop(item["id"], None)
            self.hass.async_create_task(self._run_later(item, minutes))

        return fire

    async def _run_later(self, item: dict[str, Any], minutes: int) -> None:
        allowed = allowed_entities(await self._config())
        await self._call(item, service_calls(running_actions(item), allowed, minutes=minutes))

    async def _call(self, item: dict[str, Any], calls: list[tuple[str, str, dict[str, Any]]]) -> None:
        for domain, service, data in calls:
            try:
                await self.hass.services.async_call(domain, service, data, blocking=False)
            except Exception as err:  # noqa: BLE001 - one device failing must not stop the others
                _LOGGER.warning("Automation %s: %s.%s failed: %s", item["name"], domain, service, err)

    async def _due(self, item: dict[str, Any]) -> bool:
        """Switched on, on one of its days, and with its conditions holding right now."""
        now = dt_util.now()
        trigger = item["trigger"]
        if not item["enabled"] or not runs_on(trigger, now.weekday()):
            return False
        conditions = item.get("conditions") or []
        # paddock.yaml as it is today: a device or a sensor taken out of it is not looked at any more
        reads_states = trigger["type"] == "sensor" or any(c["type"] in ("device", "sensor") for c in conditions)
        config = await self._config() if reads_states else {}
        if trigger["type"] == "sensor" and trigger["entity"] not in allowed_sensors(config):
            return False
        if not conditions:
            return True
        try:
            # from the position of the home, like the sunrise and sunset triggers: no sun entity is needed
            sun_up: bool | None = is_up(self.hass)
        except Exception:  # noqa: BLE001 - no position set: day and night are unknown, such a condition does not hold
            sun_up = None
        states: dict[str, str] = {}
        for entity in watched_entities(conditions, allowed_entities(config), allowed_sensors(config)) if reads_states else ():
            if (state := self.hass.states.get(entity)) is not None:
                states[entity] = state.state
        home = self._count_home() if self._people else None
        return conditions_met(conditions, home, sun_up, now.hour * 60 + now.minute, states, item.get("match") == "any")

    def _ends(self, item: dict[str, Any]) -> bool:
        """Does the end of this time range run? It is not tied to the day (a range started on Friday evening
        ends on Saturday morning); with conditions, only when the start ran."""
        if not item["enabled"]:
            return False
        return not item.get("conditions") or started_since(item.get("last_run"), item["trigger"]["at"], dt_util.now())

    async def _changed(self, reschedule: bool) -> None:
        self._store.async_delay_save(lambda: {"items": self.items}, 1)
        if reschedule:
            await self._schedule()
        for listener in list(self._listeners):
            listener(self.items)

    async def _schedule(self) -> None:
        """Set every timer again from the current list (cheap: a home has a handful of automations)."""
        self._unschedule()
        config = await self._config()
        self._people = people(config)
        self._home = self._count_home()

        for item in self.items:
            trigger = item["trigger"]
            kind = trigger["type"]
            if kind == "time":
                self._at(item["id"], trigger["at"], reverse=False)
                if "end" in trigger:
                    self._at(item["id"], trigger["end"], reverse=True)
            elif kind == "sun":
                track = async_track_sunrise if trigger["event"] == "sunrise" else async_track_sunset
                self._timers.append(track(self.hass, self._fire(item["id"], False), timedelta(minutes=trigger["offset"])))

        if self._people and any(i["trigger"]["type"] == "presence" for i in self.items):
            self._timers.append(async_track_state_change_event(self.hass, self._people, self._presence_changed))

        # sensors that start an automation; only those still named in paddock.yaml are listened to
        listened = sorted({i["trigger"]["entity"] for i in self.items if i["trigger"]["type"] == "sensor"} & allowed_sensors(config))
        self._sensor_state = {
            entity: state.state for entity in listened if (state := self.hass.states.get(entity)) is not None and state.state in ("on", "off")
        }
        if listened:
            self._timers.append(async_track_state_change_event(self.hass, listened, self._sensor_changed))

    def _at(self, identifier: str, clock: str, reverse: bool) -> None:
        hour, minute = (int(part) for part in clock.split(":"))
        fire = self._fire(identifier, reverse)

        @callback
        def on_time(_now: Any) -> None:
            fire()

        self._timers.append(async_track_time_change(self.hass, on_time, hour=hour, minute=minute, second=0))

    def _fire(self, identifier: str, reverse: bool) -> Callable[[], None]:
        @callback
        def fire() -> None:
            item = next((i for i in self.items if i["id"] == identifier), None)
            if item is not None:
                self.hass.async_create_task(self._triggered(item, reverse))

        return fire

    async def _triggered(self, item: dict[str, Any], reverse: bool = False) -> None:
        """Its moment has come: runs it if it is due (or, at the end of a range, if the range is to end)."""
        if not enabled(await self._config()):
            # turned off in paddock.yaml: nothing starts, but a time range that had started still ends,
            # so what it switched on is not left on
            if reverse and item["enabled"] and started_since(item.get("last_run"), item["trigger"]["at"], dt_util.now()):
                await self._run(item, reverse)
            return
        if self._ends(item) if reverse else await self._due(item):
            await self._run(item, reverse)

    def _count_home(self) -> int:
        return sum(1 for entity in self._people if (state := self.hass.states.get(entity)) is not None and state.state == "home")

    @callback
    def _presence_changed(self, _event: Event) -> None:
        before, self._home = self._home, self._count_home()
        happened = presence_event(before, self._home)
        if happened is None:
            return
        for item in self.items:
            if item["trigger"]["type"] == "presence" and item["trigger"]["event"] == happened:
                self.hass.async_create_task(self._triggered(item))


    @callback
    def _sensor_changed(self, event: Event) -> None:
        entity = event.data["entity_id"]
        new = event.data.get("new_state")
        now = new.state if new is not None else None
        happened = sensor_event(self._sensor_state.get(entity), now)
        if now in ("on", "off"):
            self._sensor_state[entity] = now
        if happened is None:
            return
        for item in self.items:
            trigger = item["trigger"]
            if trigger["type"] != "sensor" or trigger["entity"] != entity:
                continue
            # the sensor moved: a delay that was waiting for the other state to last is over
            if (cancel := self._pending.pop(item["id"], None)) is not None:
                cancel()
            if trigger["event"] != happened:
                continue
            if trigger.get("for"):
                self._pending[item["id"]] = async_call_later(self.hass, trigger["for"] * 60, self._after_delay(item["id"], entity, happened))
            else:
                self.hass.async_create_task(self._triggered(item))

    def _after_delay(self, identifier: str, entity: str, expected: str) -> Callable[[Any], None]:
        @callback
        def fire(_now: Any) -> None:
            self._pending.pop(identifier, None)
            item = next((i for i in self.items if i["id"] == identifier), None)
            state = self.hass.states.get(entity)
            # still so at the end of the delay (a sensor that stopped answering meanwhile says nothing)
            if item is not None and state is not None and state.state == expected:
                self.hass.async_create_task(self._triggered(item))

        return fire


# ---------- websocket commands (any signed-in user: see the security page of the documentation) ----------
# `id` is the number of the websocket message itself: an automation is named by `automation`.


def _manager(hass: HomeAssistant) -> Automations:
    return hass.data[DOMAIN]["automations"]


@websocket_api.websocket_command({vol.Required("type"): "paddock/automations/subscribe"})
@callback
def ws_subscribe(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    """The list now, then again after every change (a run changes `last_run`)."""

    @callback
    def forward(items: list[dict[str, Any]]) -> None:
        connection.send_message(websocket_api.event_message(msg["id"], {"items": items}))

    connection.subscriptions[msg["id"]] = _manager(hass).async_listen(forward)
    connection.send_result(msg["id"])
    forward(_manager(hass).items)


@websocket_api.websocket_command({vol.Required("type"): "paddock/automations/save", vol.Required("item"): dict})
@websocket_api.async_response
async def ws_save(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        connection.send_result(msg["id"], await _manager(hass).async_save(msg["item"]))
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_automation", str(err))


@websocket_api.websocket_command({vol.Required("type"): "paddock/automations/delete", vol.Required("automation"): str})
@websocket_api.async_response
async def ws_delete(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    await _manager(hass).async_delete(msg["automation"])
    connection.send_result(msg["id"])


@websocket_api.websocket_command({vol.Required("type"): "paddock/automations/run", vol.Required("automation"): str})
@websocket_api.async_response
async def ws_run(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        found = await _manager(hass).async_run(msg["automation"])
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_automation", str(err))
        return
    if found:
        connection.send_result(msg["id"])
    else:
        connection.send_error(msg["id"], "not_found", "No such automation")


@callback
def async_register_commands(hass: HomeAssistant) -> None:
    for command in (ws_subscribe, ws_save, ws_delete, ws_run):
        websocket_api.async_register_command(hass, command)
