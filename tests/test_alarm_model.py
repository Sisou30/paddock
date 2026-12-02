"""The rules of the alarm, without Home Assistant."""

from datetime import datetime, timedelta, timezone

import pytest

from custom_components.paddock.alarm_model import (
    DEFAULTS,
    LOCK_SECONDS,
    LOG_KEPT,
    MAX_TRIES,
    advance,
    arm,
    check_code,
    clean,
    detect,
    disarmed,
    hash_code,
    locked_until,
    logged,
    valid_code,
)
from custom_components.paddock.automations_model import Invalid

SENSORS = {"binary_sensor.living_room_person", "binary_sensor.front_door"}
PERSON = "binary_sensor.living_room_person"
NOW = datetime(2026, 6, 1, 22, 0, 0, tzinfo=timezone.utc)
SETTINGS = {**DEFAULTS, "sensors": [PERSON], "exit": 60, "entry": 30, "duration": 3}


def test_settings_keep_known_fields_and_start_as_a_trial():
    assert clean({"sensors": [PERSON, PERSON]}, SENSORS) == {"sensors": [PERSON], "exit": 60, "entry": 30, "duration": 3, "auto_arm": False, "silent": True}
    assert clean({"sensors": [], "exit": 0, "entry": 0, "duration": 10, "auto_arm": True, "silent": False, "other": 1}, SENSORS) == {
        "sensors": [],
        "exit": 0,
        "entry": 0,
        "duration": 10,
        "auto_arm": True,
        "silent": False,
    }
    # noise is asked for with an explicit false, nothing else turns the trial off
    assert clean({"silent": 0}, SENSORS)["silent"] is True


@pytest.mark.parametrize(
    "settings, code",
    [
        ("nothing", "settings"),
        ({"sensors": "all"}, "sensors"),
        ({"sensors": ["binary_sensor.neighbour_door"]}, "sensor"),
        ({"sensors": ["lock.front_door"]}, "sensor"),
        ({"sensors": [f"binary_sensor.s{i}" for i in range(30)]}, "sensors"),
        ({"exit": -1}, "exit"),
        ({"exit": 3600}, "exit"),
        ({"entry": "30"}, "entry"),
        ({"entry": True}, "entry"),
        ({"duration": 0}, "duration"),
    ],
)
def test_settings_are_refused(settings, code):
    with pytest.raises(Invalid, match=code):
        clean(settings, SENSORS)


def test_a_code_is_four_to_eight_digits_and_only_its_hash_is_kept():
    assert valid_code("1234") and valid_code("12345678")
    assert not valid_code("123") and not valid_code("123456789") and not valid_code("12a4") and not valid_code(1234)
    kept = hash_code("4321")
    assert "4321" not in str(kept) and set(kept) == {"salt", "hash"}
    assert check_code("4321", kept)
    assert not check_code("1234", kept) and not check_code("", kept) and not check_code(None, kept)
    # the same code is never kept twice the same way
    assert hash_code("4321")["hash"] != kept["hash"]
    # without a code, disarming asks nothing
    assert check_code(None, None)


def test_too_many_wrong_codes_lock_the_keypad_for_a_while():
    assert locked_until(MAX_TRIES - 1, NOW) is None
    assert locked_until(MAX_TRIES, NOW) == NOW + timedelta(seconds=LOCK_SECONDS)
    assert locked_until(0, None) is None


def test_arming_waits_for_the_exit_delay():
    state = arm(SETTINGS, NOW)
    assert state == {"state": "arming", "since": NOW.isoformat(), "until": (NOW + timedelta(seconds=60)).isoformat()}
    assert advance(state, SETTINGS, NOW + timedelta(seconds=59)) == []
    assert [s["state"] for s in advance(state, SETTINGS, NOW + timedelta(seconds=60))] == ["armed"]
    # without a delay it is armed at once
    assert arm({**SETTINGS, "exit": 0}, NOW)["state"] == "armed"


def test_a_detection_only_counts_once_armed_and_from_a_chosen_sensor():
    armed = {"state": "armed", "since": NOW.isoformat()}
    assert detect(disarmed(NOW), SETTINGS, PERSON, NOW) is None
    # people are still leaving during the exit delay
    assert detect(arm(SETTINGS, NOW), SETTINGS, PERSON, NOW) is None
    assert detect(armed, SETTINGS, "binary_sensor.front_door", NOW) is None
    pending = detect(armed, SETTINGS, PERSON, NOW)
    assert pending == {"state": "pending", "since": NOW.isoformat(), "until": (NOW + timedelta(seconds=30)).isoformat(), "sensor": PERSON}
    # a second detection during the entry delay changes nothing
    assert detect(pending, SETTINGS, PERSON, NOW) is None
    # without an entry delay it goes off at once
    assert detect(armed, {**SETTINGS, "entry": 0}, PERSON, NOW)["state"] == "triggered"


def test_the_entry_delay_sets_it_off_then_it_arms_again():
    pending = detect({"state": "armed", "since": NOW.isoformat()}, SETTINGS, PERSON, NOW)
    [triggered] = advance(pending, SETTINGS, NOW + timedelta(seconds=30))
    assert triggered["state"] == "triggered" and triggered["sensor"] == PERSON
    assert triggered["until"] == (NOW + timedelta(seconds=30, minutes=3)).isoformat()
    [again] = advance(triggered, SETTINGS, NOW + timedelta(minutes=4))
    assert again == {"state": "armed", "since": (NOW + timedelta(seconds=30, minutes=3)).isoformat()}
    # Home Assistant stopped for an hour during the entry delay: it went off, and that is over
    assert [s["state"] for s in advance(pending, SETTINGS, NOW + timedelta(hours=1))] == ["triggered", "armed"]


def test_the_history_keeps_the_last_lines():
    log = logged([], "armed", NOW)
    log = logged(log, "pending", NOW, PERSON)
    assert log == [{"at": NOW.isoformat(), "what": "armed"}, {"at": NOW.isoformat(), "what": "pending", "sensor": PERSON}]
    for _ in range(LOG_KEPT + 10):
        log = logged(log, "wrong_code", NOW)
    assert len(log) == LOG_KEPT
