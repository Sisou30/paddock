"""Automations: the rules, with nothing from Home Assistant in here (so they can be tested alone).

An automation is plain data, written by the Paddock interface and kept by the integration:

    {
      "id": "…", "name": "Pool pump", "icon": "valve", "enabled": true,
      "trigger": {"type": "time", "at": "06:00", "end": "08:00", "days": [0, 1, 2, 3, 4]},
      "conditions": [{"type": "presence", "state": "someone_home"}],
      "actions": [{"entity": "switch.pool_pump", "do": "on"}],
    }

Triggers
  manual    a button in the interface (a "mode": Leaving, Good night…)
  time      every day at `at`; with `end`, what was switched on is switched off then (and the reverse)
  sun       `offset` minutes after (or before, negative) sunrise / sunset
  presence  everyone_left: the last person leaves home · someone_arrived: the first person comes back
  sensor    a sensor of paddock.yaml turns `on` (it detects) or `off`; with `for`, once it has stayed so that many minutes
`days` (0 = Monday … 6 = Sunday) limits any of them to some days; absent or empty = every day.

Conditions (optional, never on a manual trigger): all of them must hold when the trigger fires, or nothing happens;
with "match": "any", one of them is enough. Never the kind of the trigger itself, and one of each kind, except devices
and sensors (one per device, one per sensor).
  presence  nobody_home · someone_home (counted over the people of paddock.yaml)
  sun       day · night (the sun above or below the horizon)
  time      from `after` to `before`; "22:00" to "06:00" goes through midnight
  device    a device of paddock.yaml is on / off (lights, switches, the heating) or open / closed (shutters, the gate)
  sensor    a sensor of paddock.yaml is on (it detects) / off
Sensors are those paddock.yaml names: `automations.sensors`, the presence detectors of the lights, the "person"
sensors of the cameras. An automation cannot listen to anything else.
The end of a time range is not checked again: it runs when the start ran.

Actions: on, off (lights, switches), brightness (lights that can dim: a percentage), open, close, position (shutters), scene, and for the thermostat of the home
(`home.climate`): heat (with `preset`: one of its presets, or `value`: a temperature), auto, off.
The same shapes are described for the interface in packages/core/src/domain/automations.ts: change both.
"""

from __future__ import annotations

from datetime import datetime, timedelta
import re
import uuid
from typing import Any

ENTITY_ID = re.compile(r"^[a-z_]+\.[a-z0-9_]+$")
CLOCK = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")
MAX_ACTIONS = 60
MAX_OFF_AFTER = 60  # minutes: the lights and switches an automation turns on may go off this long after
MAX_OFFSET = 180
SENSOR_DOMAINS = ("binary_sensor", "input_boolean")
MAX_SENSOR_DELAY = 120
# what the heating can be asked for: a temperature on the half degree, or one of its presets by name
HEAT_MIN, HEAT_MAX = 5, 35
PRESET = re.compile(r"^[A-Za-z0-9_ ]{1,32}$")


class Invalid(ValueError):
    """What is wrong with an automation sent by the interface (short code, shown translated there)."""


def allowed_entities(config: dict[str, Any] | None) -> dict[str, set[str]]:
    """Entity id → what an automation may do with it. Only devices already listed in paddock.yaml.

    A gate or a garage door (`home.gate`, or each command of `home.gates`) can be closed by an automation, never
    opened: nothing opens the house on its own. Only a cover can be closed. A switch, a script or a button sends one
    pulse, which opens a closed gate, so such a command is not offered at all, even when paddock.yaml lists the same
    entity as a switch or a shutter too.
    """
    config = config or {}
    out: dict[str, set[str]] = {}

    def add(entity: Any, *actions: str) -> None:
        if isinstance(entity, str) and ENTITY_ID.match(entity):
            out.setdefault(entity, set()).update(actions)

    def items(value: Any) -> list[dict[str, Any]]:
        return [v for v in value if isinstance(v, dict)] if isinstance(value, list) else []

    def block(value: Any) -> dict[str, Any]:
        return value if isinstance(value, dict) else {}

    lighting = block(config.get("lighting"))
    for light in items(lighting.get("lights")):
        entity = light.get("entity")
        # a light (not a switch, not one paddock.yaml says is on/off) can also be set to a brightness in %
        dimmable = isinstance(entity, str) and entity.startswith("light.") and light.get("dimmable") is not False
        add(entity, "on", "off", *(("brightness",) if dimmable else ()))
    for scene in items(lighting.get("scenes")):
        add(scene.get("entity"), "scene")
    for cover in items(config.get("covers")):
        add(cover.get("entity"), "open", "close", "position")
    outdoor = block(config.get("outdoor"))
    pool_tiles = [block(outdoor.get("poolDevice")), *items(outdoor.get("poolDevices"))]
    for device in [*pool_tiles, *items(outdoor.get("devices"))]:
        entity = device.get("entity")
        # a tile that only reads a state (a pump with its own mode) cannot be switched on or off
        if isinstance(entity, str) and not entity.startswith(("sensor.", "binary_sensor.")):
            add(entity, "on", "off")
    home = block(config.get("home"))
    add(block(home.get("cinema")).get("amplifier"), "on", "off")
    climate = block(home.get("climate")).get("entity")
    if isinstance(climate, str) and climate.startswith("climate."):
        add(climate, "heat", "auto", "off")
    gates = [block(home.get("gate")).get("entity"), *(block(entry).get("command") for entry in items(home.get("gates")))]
    for gate in gates:
        if isinstance(gate, str):
            out.pop(gate, None)
            if gate.startswith("cover."):
                add(gate, "close")
    return out


def enabled(config: dict[str, Any] | None) -> bool:
    """False when paddock.yaml turns the automations off (`automations: {enabled: false}`): none is saved or run."""
    block = (config or {}).get("automations")
    return not (isinstance(block, dict) and block.get("enabled") is False)


def allowed_sensors(config: dict[str, Any] | None) -> set[str]:
    """Sensors an automation may start from or ask about: only those paddock.yaml already names.

    `automations.sensors`, the presence detector of each light, the "person" sensor of each camera.
    """
    config = config or {}
    out: set[str] = set()

    def add(entity: Any) -> None:
        if isinstance(entity, str) and ENTITY_ID.match(entity) and entity.split(".")[0] in SENSOR_DOMAINS:
            out.add(entity)

    def items(value: Any) -> list[dict[str, Any]]:
        return [v for v in value if isinstance(v, dict)] if isinstance(value, list) else []

    def block(value: Any) -> dict[str, Any]:
        return value if isinstance(value, dict) else {}

    for sensor in items(block(config.get("automations")).get("sensors")):
        add(sensor.get("entity"))
    for light in items(block(config.get("lighting")).get("lights")):
        add(light.get("presence"))
    for camera in items(block(config.get("cameras")).get("list")):
        add(camera.get("person"))
    return out


def people(config: dict[str, Any] | None) -> list[str]:
    """Person entities of paddock.yaml (who counts for "everyone left")."""
    listed = (config or {}).get("people")
    if not isinstance(listed, list):
        return []
    return [p["entity"] for p in listed if isinstance(p, dict) and isinstance(p.get("entity"), str)]


def _days(value: Any) -> list[int]:
    if value in (None, []):
        return []
    if not isinstance(value, list) or any(not isinstance(d, int) or isinstance(d, bool) or not 0 <= d <= 6 for d in value):
        raise Invalid("days")
    return sorted(set(value))


def _trigger(value: Any, sensors: set[str]) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise Invalid("trigger")
    kind = value.get("type")
    if kind == "manual":
        return {"type": "manual"}
    out: dict[str, Any] = {"type": kind}
    if kind == "time":
        at, end = value.get("at"), value.get("end")
        if not isinstance(at, str) or not CLOCK.match(at):
            raise Invalid("time")
        out["at"] = at
        if end not in (None, ""):
            if not isinstance(end, str) or not CLOCK.match(end) or end == at:
                raise Invalid("end")
            out["end"] = end
    elif kind == "sun":
        offset = value.get("offset", 0)
        if value.get("event") not in ("sunrise", "sunset"):
            raise Invalid("trigger")
        if not isinstance(offset, int) or isinstance(offset, bool) or abs(offset) > MAX_OFFSET:
            raise Invalid("offset")
        out.update(event=value["event"], offset=offset)
    elif kind == "presence":
        if value.get("event") not in ("everyone_left", "someone_arrived"):
            raise Invalid("trigger")
        out["event"] = value["event"]
    elif kind == "sensor":
        entity, delay = value.get("entity"), value.get("for", 0)
        if not isinstance(entity, str) or entity not in sensors:
            raise Invalid("sensor")
        if value.get("event") not in ("on", "off"):
            raise Invalid("trigger")
        if delay is None:
            delay = 0
        if not isinstance(delay, int) or isinstance(delay, bool) or not 0 <= delay <= MAX_SENSOR_DELAY:
            raise Invalid("delay")
        out.update(entity=entity, event=value["event"])
        if delay:
            out["for"] = delay
    else:
        raise Invalid("trigger")
    days = _days(value.get("days"))
    if days:
        out["days"] = days
    return out


CONDITION_STATES = {"presence": ("nobody_home", "someone_home"), "sun": ("day", "night")}
CONDITION_ORDER = ("presence", "sun", "time")
MAX_DEVICE_CONDITIONS = 8
MAX_SENSOR_CONDITIONS = 8


def device_states(actions: set[str] | None) -> tuple[str, ...]:
    """What a condition can ask of a device, from what an automation may do with it. A scene has no state."""
    actions = actions or set()
    if actions & {"on", "off"}:
        return ("on", "off")
    if actions & {"open", "close"}:
        return ("open", "closed")
    return ()


def _conditions(value: Any, trigger_kind: str, allowed: dict[str, set[str]], sensors: set[str]) -> list[dict[str, Any]]:
    """Checked and in a fixed order. What the trigger has no use for is dropped rather than refused:
    a button has no conditions, and "when everyone has left, if nobody is home" says nothing."""
    if value in (None, []):
        return []
    if not isinstance(value, list) or len(value) > len(CONDITION_ORDER) + MAX_DEVICE_CONDITIONS + MAX_SENSOR_CONDITIONS:
        raise Invalid("conditions")
    found: dict[str, dict[str, Any]] = {}
    devices: dict[str, dict[str, Any]] = {}
    watched: dict[str, dict[str, Any]] = {}
    for item in value:
        kind = item.get("type") if isinstance(item, dict) else None
        if kind == "sensor":
            entity, state = item.get("entity"), item.get("state")
            if not isinstance(entity, str) or entity not in sensors or state not in ("on", "off"):
                raise Invalid("sensor")
            if entity in watched or len(watched) == MAX_SENSOR_CONDITIONS:
                raise Invalid("conditions")
            watched[entity] = {"type": kind, "entity": entity, "state": state}
            continue
        if kind == "device":
            entity, state = item.get("entity"), item.get("state")
            # like actions: only the devices of paddock.yaml, so that an automation cannot be used to watch anything else
            if not isinstance(entity, str) or state not in device_states(allowed.get(entity)):
                raise Invalid("device")
            if entity in devices or len(devices) == MAX_DEVICE_CONDITIONS:
                raise Invalid("conditions")
            devices[entity] = {"type": kind, "entity": entity, "state": state}
            continue
        if kind not in CONDITION_ORDER or kind in found:
            raise Invalid("conditions")
        if kind == "time":
            after, before = item.get("after"), item.get("before")
            if not isinstance(after, str) or not isinstance(before, str) or not CLOCK.match(after) or not CLOCK.match(before) or after == before:
                raise Invalid("condition")
            found[kind] = {"type": kind, "after": after, "before": before}
        else:
            if item.get("state") not in CONDITION_STATES[kind]:
                raise Invalid("conditions")
            found[kind] = {"type": kind, "state": item["state"]}
    if trigger_kind == "manual":
        return []
    return [found[kind] for kind in CONDITION_ORDER if kind in found and kind != trigger_kind] + list(devices.values()) + list(watched.values())


def _action(value: Any, allowed: dict[str, set[str]]) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise Invalid("action")
    entity, do = value.get("entity"), value.get("do")
    if not isinstance(entity, str) or do not in allowed.get(entity, ()):
        raise Invalid("device")
    out: dict[str, Any] = {"entity": entity, "do": do}
    if do == "position":
        position = value.get("value")
        if not isinstance(position, int) or isinstance(position, bool) or not 0 <= position <= 100:
            raise Invalid("position")
        out["value"] = position
    if do == "brightness":
        brightness = value.get("value")
        if not isinstance(brightness, int) or isinstance(brightness, bool) or not 1 <= brightness <= 100:
            raise Invalid("brightness")
        out["value"] = brightness
    if do == "heat":
        temperature, preset = value.get("value"), value.get("preset")
        if temperature is not None:
            if not isinstance(temperature, (int, float)) or isinstance(temperature, bool) or not HEAT_MIN <= temperature <= HEAT_MAX:
                raise Invalid("temperature")
            out["value"] = round(temperature * 2) / 2
        if preset is not None:
            if not isinstance(preset, str) or not PRESET.match(preset):
                raise Invalid("preset")
            out["preset"] = preset
    return out


def clean(item: Any, allowed: dict[str, set[str]], sensors: set[str] | None = None) -> dict[str, Any]:
    """An automation as it will be kept: checked, with nothing but the known fields. Raises Invalid.

    allowed: the devices of paddock.yaml and what may be done with each (`allowed_entities`).
    sensors: the sensors of paddock.yaml (`allowed_sensors`); none when left out.
    """
    sensors = sensors or set()
    if not isinstance(item, dict):
        raise Invalid("automation")
    name = item.get("name")
    if not isinstance(name, str) or not name.strip() or len(name) > 60:
        raise Invalid("name")
    icon = item.get("icon") if isinstance(item.get("icon"), str) and re.match(r"^[a-z0-9_]{1,40}$", item["icon"]) else "bolt"
    actions = item.get("actions")
    if not isinstance(actions, list) or not actions or len(actions) > MAX_ACTIONS:
        raise Invalid("actions")
    cleaned = [_action(a, allowed) for a in actions]
    off_after = item.get("offAfter")
    if off_after is not None and (not isinstance(off_after, int) or isinstance(off_after, bool) or not 1 <= off_after <= MAX_OFF_AFTER):
        raise Invalid("offAfter")
    if len({a["entity"] for a in cleaned}) != len(cleaned):
        raise Invalid("actions")
    identifier = item.get("id")
    trigger = _trigger(item.get("trigger"), sensors)
    conditions = _conditions(item.get("conditions"), trigger["type"], allowed, sensors)
    match = item.get("match")
    if match not in (None, "all", "any"):
        raise Invalid("conditions")
    return {
        "id": identifier if isinstance(identifier, str) and re.match(r"^[a-f0-9]{8,32}$", identifier) else uuid.uuid4().hex[:12],
        "name": name.strip(),
        "icon": icon,
        "enabled": item.get("enabled") is not False,
        "trigger": trigger,
        # absent when there is none: an automation without conditions is kept as it always was
        **({"conditions": conditions} if conditions else {}),
        # "one is enough" only means something from two conditions on
        **({"match": "any"} if match == "any" and len(conditions) >= 2 else {}),
        "actions": cleaned,
        **({"offAfter": off_after} if off_after else {}),
    }


Call = tuple[str, str, dict[str, Any]]


def running_actions(item: dict[str, Any]) -> list[dict[str, Any]]:
    """What the automation does when it starts: its actions, and with `offAfter`, the switching off of what it turns on."""
    actions = list(item["actions"])
    minutes = item.get("offAfter")
    if minutes:
        actions += [{"entity": a["entity"], "do": "off", "after": minutes} for a in item["actions"] if a["do"] in ("on", "brightness")]
    return actions


def delays(actions: list[dict[str, Any]]) -> list[int]:
    """The minutes after which some action waits, in order (none for the actions that run at once)."""
    return sorted({action["after"] for action in actions if action.get("after")})


def service_calls(actions: list[dict[str, Any]], allowed: dict[str, set[str]], reverse: bool = False, minutes: int = 0) -> list[Call]:
    """Home Assistant service calls for the actions still allowed today.

    minutes: only the actions that wait that many minutes (0: the ones that run at once).
    reverse: the end of a time range — what was switched on goes off and the reverse; shutters and scenes are left alone.
    The heating that was started stops, and the one that was stopped heats again, with the setting it has.
    An action that waits is not reversed: the end of a range does not cancel it.
    """
    groups: dict[tuple[str, str], list[str]] = {}
    out: list[Call] = []
    for action in actions:
        entity, do = action["entity"], action["do"]
        if (action.get("after") or 0) != minutes or do not in allowed.get(entity, ()):
            continue
        if reverse and action.get("after"):
            continue
        if "heat" in allowed[entity]:
            # a thermostat: its mode first (many ignore a setting while off), then what it is asked for
            mode = do if not reverse else "heat" if do == "off" else "off"
            out.append(("climate", "set_hvac_mode", {"entity_id": entity, "hvac_mode": mode}))
            if do == "heat" and not reverse:
                if "preset" in action:
                    out.append(("climate", "set_preset_mode", {"entity_id": entity, "preset_mode": action["preset"]}))
                if "value" in action:
                    out.append(("climate", "set_temperature", {"entity_id": entity, "temperature": action["value"]}))
            continue
        if reverse:
            # the end of a range: a light set to a brightness goes off, as one set to "on" does
            if do not in ("on", "off", "brightness"):
                continue
            do = "on" if do == "off" else "off"
        if do == "position":
            out.append(("cover", "set_cover_position", {"entity_id": entity, "position": action["value"]}))
            continue
        if do == "brightness":
            out.append(("light", "turn_on", {"entity_id": entity, "brightness_pct": action["value"]}))
            continue
        service = {
            "on": ("homeassistant", "turn_on"),
            "off": ("homeassistant", "turn_off"),
            "open": ("cover", "open_cover"),
            "close": ("cover", "close_cover"),
            "scene": ("scene", "turn_on"),
        }[do]
        groups.setdefault(service, []).append(entity)
    return [(domain, name, {"entity_id": entities}) for (domain, name), entities in groups.items()] + out


def runs_on(trigger: dict[str, Any], weekday: int) -> bool:
    """Is this trigger active on that day (0 = Monday)?"""
    days = trigger.get("days")
    return not days or weekday in days


def presence_event(home_before: int, home_now: int) -> str | None:
    """What a change in the number of people at home means."""
    if home_before > 0 and home_now == 0:
        return "everyone_left"
    if home_before == 0 and home_now > 0:
        return "someone_arrived"
    return None


def _minutes(clock: str) -> int:
    hour, minute = clock.split(":")
    return int(hour) * 60 + int(minute)


# a thermostat is "on" in any of its modes but off
DEVICE_HOLDS = {
    "on": ("on", "heat", "auto", "cool", "heat_cool", "dry", "fan_only"),
    "off": ("off",),
    "open": ("open", "opening", "closing"),
    "closed": ("closed",),
}


def _holds(condition: dict[str, Any], home: int | None, sun_up: bool | None, minute_of_day: int, states: dict[str, str]) -> bool:
    kind = condition["type"]
    if kind == "presence":
        return home is not None and (home == 0) == (condition["state"] == "nobody_home")
    if kind == "sun":
        return sun_up is not None and sun_up == (condition["state"] == "day")
    if kind == "time":
        after, before = _minutes(condition["after"]), _minutes(condition["before"])
        return after <= minute_of_day < before if after < before else minute_of_day >= after or minute_of_day < before
    if kind == "device":
        # a shutter half-way or still moving is not closed; a device that does not answer is in no state at all
        return states.get(condition["entity"]) in DEVICE_HOLDS.get(condition["state"], ())
    if kind == "sensor":
        # a sensor that does not answer neither detects nor rests
        return states.get(condition["entity"]) == condition["state"]
    return False


def conditions_met(
    conditions: list[dict[str, Any]] | None,
    home: int | None,
    sun_up: bool | None,
    minute_of_day: int,
    states: dict[str, str] | None = None,
    any_is_enough: bool = False,
) -> bool:
    """Do the conditions hold now? All of them, or one of them when `any_is_enough`.

    home: people at home, None when paddock.yaml lists nobody. sun_up: None when Home Assistant does not know.
    states: entity id → state, for the devices the conditions may look at.
    What cannot be known does not hold: when in doubt, an automation does nothing.
    """
    if not conditions:
        return True
    results = (_holds(condition, home, sun_up, minute_of_day, states or {}) for condition in conditions)
    return any(results) if any_is_enough else all(results)


def watched_entities(conditions: list[dict[str, Any]] | None, allowed: dict[str, set[str]], sensors: set[str] | None = None) -> list[str]:
    """Devices and sensors whose state the conditions need, among those still in paddock.yaml."""
    out: list[str] = []
    for condition in conditions or []:
        if condition["type"] == "device" and condition["state"] in device_states(allowed.get(condition["entity"])):
            out.append(condition["entity"])
        elif condition["type"] == "sensor" and condition["entity"] in (sensors or ()):
            out.append(condition["entity"])
    return out


def sensor_event(before: str | None, now: str | None) -> str | None:
    """What a change of a sensor means: "on" (it starts detecting), "off" (it stops), or nothing.

    `before` is its last real state: a sensor that stopped answering and comes back in the state it had
    did not detect anything new, and one never seen before has no change to tell.
    """
    if now not in ("on", "off") or before not in ("on", "off") or before == now:
        return None
    return now


def started_since(last_run: Any, at: str, now: datetime) -> bool:
    """Has this time range run since its last start time? (`now` is local and aware, `last_run` an ISO time.)

    Asked at the end of a range that has conditions: what the start left alone, the end leaves alone too.
    """
    if not isinstance(last_run, str):
        return False
    try:
        ran = datetime.fromisoformat(last_run)
    except ValueError:
        return False
    if ran.tzinfo is None:
        return False
    hour, minute = (int(part) for part in at.split(":"))
    start = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
    if start > now:
        start -= timedelta(days=1)
    return ran >= start
