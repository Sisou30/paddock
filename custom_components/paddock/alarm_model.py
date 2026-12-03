"""The alarm: its rules, with nothing from Home Assistant in here (so they can be tested alone).

One alarm for the home, set up from the Paddock interface and kept by the integration:

    {
      "sensors": ["binary_sensor.living_room_person", "binary_sensor.front_door"],
      "exit": 60, "entry": 30, "duration": 3, "auto_arm": false, "zone": "zone.home",
      "ignore_untracked": false, "silent": true,
    }

Settings
  sensors   the sensors of paddock.yaml that set it off once armed (the same list as for automations)
  exit      seconds between "arm" and armed: the time to leave
  entry     seconds between a detection and the alarm: the time to type the code
  duration  minutes it stays set off; then it is armed again, ready for the next detection
  auto_arm  armed by itself when the last person of paddock.yaml has left `zone`
  zone      a zone of Home Assistant, drawn on its map (zone.home by default): inside it nobody arms the alarm
  ignore_untracked
            false (the default): a person Home Assistant cannot place (no tracker, "unknown") may be inside, so
            the alarm does not arm by itself. true: only the people it can place count.
  silent    a trial: it goes through its states and writes its history, and nothing else happens
A code (4 to 8 digits) can be asked to disarm it. Only its salted hash is kept, never the code.

States
  disarmed → arming (exit delay) → armed → pending (entry delay) → triggered → armed again after `duration`
  Disarming leads back to "disarmed" from any of them.

The same shapes are described for the interface in packages/core/src/domain/alarm.ts: change both.
"""

from __future__ import annotations

from datetime import datetime, timedelta
import hashlib
import hmac
import math
import re
import secrets
from typing import Any

from .automations_model import ENTITY_ID, Invalid

STATES = ("disarmed", "arming", "armed", "pending", "triggered")
MAX_SENSORS = 24
MAX_EXIT = 900
MAX_ENTRY = 300
MAX_DURATION = 30
DEFAULTS: dict[str, Any] = {
    "sensors": [],
    "exit": 60,
    "entry": 30,
    "duration": 3,
    "auto_arm": False,
    "zone": "zone.home",
    "ignore_untracked": False,
    "silent": True,
}
ZONE = re.compile(r"^zone\.[a-z0-9_]+$")

CODE = re.compile(r"^\d{4,8}$")
HASH_ROUNDS = 120_000
# wrong codes in a row before the keypad is refused for a while
MAX_TRIES = 5
LOCK_SECONDS = 60
LOG_KEPT = 40


def _whole(value: Any, low: int, high: int, code: str) -> int:
    if not isinstance(value, int) or isinstance(value, bool) or not low <= value <= high:
        raise Invalid(code)
    return value


def _zone(value: Any) -> str:
    if not isinstance(value, str) or not ZONE.match(value):
        raise Invalid("zone")
    return value


def clean(value: Any, sensors: set[str]) -> dict[str, Any]:
    """The settings as kept, or Invalid with the name of what is wrong. Only sensors paddock.yaml names."""
    if not isinstance(value, dict):
        raise Invalid("settings")
    chosen = value.get("sensors", [])
    if not isinstance(chosen, list) or len(chosen) > MAX_SENSORS:
        raise Invalid("sensors")
    kept: list[str] = []
    for entity in chosen:
        if not isinstance(entity, str) or not ENTITY_ID.match(entity) or entity not in sensors:
            raise Invalid("sensor")
        if entity not in kept:
            kept.append(entity)
    return {
        "sensors": kept,
        "exit": _whole(value.get("exit", DEFAULTS["exit"]), 0, MAX_EXIT, "exit"),
        "entry": _whole(value.get("entry", DEFAULTS["entry"]), 0, MAX_ENTRY, "entry"),
        "duration": _whole(value.get("duration", DEFAULTS["duration"]), 1, MAX_DURATION, "duration"),
        "auto_arm": value.get("auto_arm") is True,
        "zone": _zone(value.get("zone", DEFAULTS["zone"])),
        "ignore_untracked": value.get("ignore_untracked") is True,
        # anything but an explicit false keeps the trial on: noise is asked for, never assumed
        "silent": value.get("silent") is not False,
    }


# ---------- where people are, with respect to the zone ----------

UNPLACED = ("unknown", "unavailable", "")


def _distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    rad = math.radians
    a = math.sin(rad(lat2 - lat1) / 2) ** 2 + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(rad(lon2 - lon1) / 2) ** 2
    return 2 * 6_371_000 * math.asin(math.sqrt(a))


def _number(value: Any) -> float | None:
    return float(value) if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def _circle(zone: dict[str, Any] | None) -> tuple[float, float, float] | None:
    attrs = (zone or {}).get("attributes") or {}
    lat, lon, radius = _number(attrs.get("latitude")), _number(attrs.get("longitude")), _number(attrs.get("radius"))
    return (lat, lon, radius) if lat is not None and lon is not None and radius is not None else None


def whereabouts(person: dict[str, Any] | None, zone: dict[str, Any] | None, zones: list[dict[str, Any]]) -> str:
    """Where a person is with respect to the chosen zone: "inside", "outside" or "unknown".

    `person` and the zones are states as plain data: {"entity_id", "state", "attributes"}.
    With a position (a phone's GPS), its distance to the centre decides, its accuracy counting towards inside:
    an alarm armed by mistake with someone at home is worse than one armed a little late.
    Without one, its state does: a zone it is in counts as inside when that zone is the chosen one or lies
    within it (Home Assistant names the smallest zone a person is in, so "home" inside a wider zone is inside).
    "not_home" is outside. No tracker, "unknown", "unavailable": unknown.
    """
    if person is None or person.get("state") in UNPLACED:
        return "unknown"
    circle = _circle(zone)
    if circle is None:
        # the zone was deleted or has no position: nobody can be said to have left it
        return "unknown"
    lat, lon, radius = circle
    attrs = person.get("attributes") or {}
    plat, plon = _number(attrs.get("latitude")), _number(attrs.get("longitude"))
    if plat is not None and plon is not None:
        accuracy = min(_number(attrs.get("gps_accuracy")) or 0.0, radius)
        return "inside" if _distance_m(lat, lon, plat, plon) - accuracy <= radius else "outside"
    state = person["state"]
    if state == "not_home":
        return "outside"
    named = next(
        (
            z
            for z in zones
            if (state == "home" and z.get("entity_id") == "zone.home")
            or str((z.get("attributes") or {}).get("friendly_name", "")).casefold() == state.casefold()
        ),
        None,
    )
    if named is None:
        return "outside"
    if named.get("entity_id") == (zone or {}).get("entity_id"):
        return "inside"
    small = _circle(named)
    return "inside" if small is not None and _distance_m(lat, lon, small[0], small[1]) <= radius else "outside"


def may_arm(places: list[str], ignore_untracked: bool) -> str | None:
    """Can the alarm arm by itself now? None when it can; else why not: "inside", "unknown" or "nobody"."""
    if "inside" in places:
        return "inside"
    if "unknown" in places and not ignore_untracked:
        return "unknown"
    if "outside" not in places:
        # nobody can be placed: nobody can be said to have left
        return "nobody"
    return None


# ---------- the code ----------


def valid_code(code: Any) -> bool:
    return isinstance(code, str) and bool(CODE.match(code))


def hash_code(code: str, salt: str | None = None) -> dict[str, str]:
    """What is kept of a code. Slow on purpose: run it outside the event loop."""
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", code.encode(), bytes.fromhex(salt), HASH_ROUNDS)
    return {"salt": salt, "hash": digest.hex()}


def check_code(code: Any, kept: dict[str, str] | None) -> bool:
    """Is this the code? Without a code kept, anything passes. Slow on purpose, like hash_code."""
    if not kept:
        return True
    if not isinstance(code, str) or not code:
        return False
    return hmac.compare_digest(hash_code(code, kept["salt"])["hash"], kept["hash"])


def locked_until(tries: int, last_wrong: datetime | None) -> datetime | None:
    """Until when the keypad refuses everything, after too many wrong codes in a row."""
    if tries < MAX_TRIES or last_wrong is None:
        return None
    return last_wrong + timedelta(seconds=LOCK_SECONDS)


# ---------- the states ----------


def _state(name: str, now: datetime, until: datetime | None = None, sensor: str | None = None) -> dict[str, Any]:
    out: dict[str, Any] = {"state": name, "since": now.isoformat()}
    if until is not None:
        out["until"] = until.isoformat()
    if sensor is not None:
        out["sensor"] = sensor
    return out


def disarmed(now: datetime) -> dict[str, Any]:
    return _state("disarmed", now)


def arm(settings: dict[str, Any], now: datetime) -> dict[str, Any]:
    """Armed at once without an exit delay, else after it."""
    if settings["exit"] <= 0:
        return _state("armed", now)
    return _state("arming", now, now + timedelta(seconds=settings["exit"]))


def detect(state: dict[str, Any], settings: dict[str, Any], entity: str, now: datetime) -> dict[str, Any] | None:
    """A sensor has just detected something: the new state, or None when it changes nothing.

    Only once armed, and only a sensor of the settings. During the exit delay people are still leaving;
    during the entry delay or the alarm, a second sensor adds nothing.
    """
    if state["state"] != "armed" or entity not in settings["sensors"]:
        return None
    if settings["entry"] <= 0:
        return _state("triggered", now, now + timedelta(minutes=settings["duration"]), entity)
    return _state("pending", now, now + timedelta(seconds=settings["entry"]), entity)


def advance(state: dict[str, Any], settings: dict[str, Any], now: datetime) -> list[dict[str, Any]]:
    """The states gone through since `state`, as time passed (none when nothing is due yet).

    Several at once after Home Assistant was stopped for a while: an entry delay that ran out while it
    was down has set the alarm off, and that alarm may be over too.
    """
    steps: list[dict[str, Any]] = []
    current = state
    while "until" in current:
        due = datetime.fromisoformat(current["until"])
        if due > now:
            break
        if current["state"] == "arming":
            current = _state("armed", due)
        elif current["state"] == "pending":
            current = _state("triggered", due, due + timedelta(minutes=settings["duration"]), current.get("sensor"))
        elif current["state"] == "triggered":
            current = _state("armed", due)
        else:
            break
        steps.append(current)
    return steps


def logged(log: list[dict[str, Any]], what: str, at: datetime, sensor: str | None = None) -> list[dict[str, Any]]:
    """The history with one more line, the oldest dropped.

    `what`: a state, or ended, wrong_code, auto (armed by itself), auto_blocked (everyone placed has left the zone,
    but someone could not be placed, so it did not arm).
    """
    entry: dict[str, Any] = {"at": at.isoformat(), "what": what}
    if sensor is not None:
        entry["sensor"] = sensor
    return [*log, entry][-LOG_KEPT:]
