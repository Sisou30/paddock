"""The alarm: its rules, with nothing from Home Assistant in here (so they can be tested alone).

One alarm for the home, set up from the Paddock interface and kept by the integration:

    {
      "sensors": ["binary_sensor.living_room_person", "binary_sensor.front_door"],
      "exit": 60, "entry": 30, "duration": 3, "auto_arm": false, "silent": true,
    }

Settings
  sensors   the sensors of paddock.yaml that set it off once armed (the same list as for automations)
  exit      seconds between "arm" and armed: the time to leave
  entry     seconds between a detection and the alarm: the time to type the code
  duration  minutes it stays set off; then it is armed again, ready for the next detection
  auto_arm  armed by itself when the last person leaves home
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
import re
import secrets
from typing import Any

from .automations_model import ENTITY_ID, Invalid

STATES = ("disarmed", "arming", "armed", "pending", "triggered")
MAX_SENSORS = 24
MAX_EXIT = 900
MAX_ENTRY = 300
MAX_DURATION = 30
DEFAULTS: dict[str, Any] = {"sensors": [], "exit": 60, "entry": 30, "duration": 3, "auto_arm": False, "silent": True}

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
        # anything but an explicit false keeps the trial on: noise is asked for, never assumed
        "silent": value.get("silent") is not False,
    }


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
    """The history with one more line, the oldest dropped. `what`: a state, or ended, wrong_code, auto."""
    entry: dict[str, Any] = {"at": at.isoformat(), "what": what}
    if sensor is not None:
        entry["sensor"] = sensor
    return [*log, entry][-LOG_KEPT:]
