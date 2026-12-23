"""The rules of the alarm, without Home Assistant."""

from datetime import datetime, timedelta, timezone

import pytest

from custom_components.paddock.alarm_model import (
    DEFAULTS,
    arrival_disarms,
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
    may_arm,
    whereabouts,
    valid_code,
)
from custom_components.paddock.alarm_model import MESSAGES, left_open, notification
from custom_components.paddock.automations_model import Invalid

SENSORS = {"binary_sensor.living_room_person", "binary_sensor.front_door"}
PERSON = "binary_sensor.living_room_person"
NOW = datetime(2026, 6, 1, 22, 0, 0, tzinfo=timezone.utc)
SETTINGS = {**DEFAULTS, "sensors": [PERSON], "exit": 60, "entry": 30, "duration": 3}


def test_settings_keep_known_fields_and_start_as_a_trial():
    assert clean({"sensors": [PERSON, PERSON]}, SENSORS) == {
        "sensors": [PERSON],
        "exit": 60,
        "entry": 30,
        "duration": 3,
        "auto_arm": False,
        "auto_disarm": False,
        "zone": "zone.home",
        "ignore_untracked": False,
        "silent": True,
        "notify": [],
    }
    assert clean({"sensors": [], "exit": 0, "entry": 0, "duration": 10, "auto_arm": True, "silent": False, "other": 1}, SENSORS) == {
        "sensors": [],
        "exit": 0,
        "entry": 0,
        "duration": 10,
        "auto_arm": True,
        "auto_disarm": False,
        "zone": "zone.home",
        "ignore_untracked": False,
        "silent": False,
        "notify": [],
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
        ({"zone": "person.alex"}, "zone"),
        ({"zone": 3}, "zone"),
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


def _entity(entity_id, state, **attributes):
    return {"entity_id": entity_id, "state": state, "attributes": attributes}


# a home zone of 100 m, a wider one of 500 m around it, an office 5 km away
HOME = _entity("zone.home", "1", latitude=45.0, longitude=5.0, radius=100, friendly_name="Home")
STREET = _entity("zone.street", "0", latitude=45.0, longitude=5.0, radius=500, friendly_name="Street")
OFFICE = _entity("zone.office", "0", latitude=45.045, longitude=5.0, radius=100, friendly_name="Office")
ZONES = [HOME, STREET, OFFICE]


def _north(metres):
    return 45.0 + metres / 111_195


def test_a_phone_is_placed_by_its_distance_its_accuracy_counting_towards_inside():
    def at(metres, accuracy=10):
        return _entity("person.alex", "not_home", latitude=_north(metres), longitude=5.0, gps_accuracy=accuracy)

    assert whereabouts(at(300), STREET, ZONES) == "inside"
    assert whereabouts(at(300), HOME, ZONES) == "outside"
    assert whereabouts(at(560, accuracy=80), STREET, ZONES) == "inside"
    assert whereabouts(at(700), STREET, ZONES) == "outside"


def test_to_disarm_a_position_is_inside_only_when_its_whole_accuracy_is():
    def at(metres, accuracy):
        return _entity("person.alex", "not_home", latitude=_north(metres), longitude=5.0, gps_accuracy=accuracy)

    # 150 m from a 100 m zone with a 80 m accuracy: it may be inside, so it counts for arming but not for disarming
    assert whereabouts(at(150, 80), HOME, ZONES) == "inside"
    assert whereabouts(at(150, 80), HOME, ZONES, strict=True) == "outside"
    # a poor fix far away is not made inside by an accuracy wider than the zone
    assert whereabouts(at(300, 500), HOME, ZONES) == "outside"
    assert whereabouts(at(300, 500), HOME, ZONES, strict=True) == "outside"
    # a precise fix inside: inside either way
    assert whereabouts(at(30, 10), HOME, ZONES, strict=True) == "inside"
    assert whereabouts(at(95, 10), HOME, ZONES, strict=True) == "outside"
    # without a position, the zone Home Assistant names decides, as ever
    assert whereabouts(_entity("person.alex", "home"), HOME, ZONES, strict=True) == "inside"
    assert whereabouts(_entity("person.alex", "unknown"), HOME, ZONES, strict=True) == "unknown"


def test_disarming_by_itself_needs_arming_by_itself():
    assert clean({"auto_arm": True, "auto_disarm": True}, SENSORS)["auto_disarm"] is True
    assert clean({"auto_arm": False, "auto_disarm": True}, SENSORS)["auto_disarm"] is False
    assert clean({"auto_disarm": True}, SENSORS)["auto_disarm"] is False


def test_phones_are_told_who_came_home():
    told = notification("auto_disarm", "en", "Sam")
    assert told["title"] == "Alarm disarmed" and told["message"] == "Sam came home: it disarmed by itself."
    assert notification("auto_disarm", "fr", "Sam")["title"] == "Alarme désarmée"


def test_a_tracker_without_position_is_placed_by_the_zone_it_names():
    assert whereabouts(_entity("person.alex", "home"), HOME, ZONES) == "inside"
    # Home Assistant names the smallest zone: home lies within the wider one
    assert whereabouts(_entity("person.alex", "home"), STREET, ZONES) == "inside"
    assert whereabouts(_entity("person.alex", "Office"), STREET, ZONES) == "outside"
    assert whereabouts(_entity("person.alex", "not_home"), STREET, ZONES) == "outside"


def test_nobody_is_placed_without_a_tracker_nor_once_the_zone_is_gone():
    assert whereabouts(_entity("person.sam", "unknown"), HOME, ZONES) == "unknown"
    assert whereabouts(None, HOME, ZONES) == "unknown"
    assert whereabouts(_entity("person.alex", "home"), None, ZONES) == "unknown"


def test_it_arms_by_itself_only_when_nobody_is_inside_and_by_default_everyone_is_placed():
    assert may_arm(["outside", "outside"], False) is None
    assert may_arm(["outside", "inside"], True) == "inside"
    assert may_arm(["outside", "unknown"], False) == "unknown"
    assert may_arm(["outside", "unknown"], True) is None
    assert may_arm(["unknown"], True) == "nobody"


def test_phones_are_told_in_the_language_of_paddock_yaml():
    told = notification("pending", "fr", "Présence salon", 30)
    assert told["title"] == "Alarme : détection"
    assert told["message"] == "Présence salon. Elle se déclenche dans 30 s si personne ne la désarme."
    assert told["data"]["push"]["interruption-level"] == "time-sensitive"
    # a language it has no words for: English; arming by itself is not urgent
    assert notification("auto", "pt-BR")["title"] == "Alarm armed"
    assert notification("auto", "en")["data"]["push"]["interruption-level"] == "active"
    # every language says every message, with the same blanks
    for texts in MESSAGES.values():
        assert texts.keys() == MESSAGES["en"].keys()
        for what, (_, message) in texts.items():
            assert ("{n}" in message) == ("{n}" in MESSAGES["en"][what][1])


def test_only_open_doors_and_windows_are_said_left_open():
    sensors = {"binary_sensor.kitchen": "on", "binary_sensor.front": "off", "binary_sensor.hall_motion": "on"}
    classes = {"binary_sensor.kitchen": "window", "binary_sensor.front": "door", "binary_sensor.hall_motion": "motion"}
    assert left_open(sensors, classes) == ["binary_sensor.kitchen"]
    assert "Kitchen" in notification("auto_open", "en", "Kitchen")["message"]


def test_only_phones_of_the_home_assistant_app_can_be_told():
    assert clean({"notify": ["mobile_app_pixel_de_sam", "mobile_app_pixel_de_sam"]}, SENSORS)["notify"] == ["mobile_app_pixel_de_sam"]
    for wrong in (["send_message"], ["mobile_app_"], "mobile_app_x", [1], ["mobile_app_x"] * 9):
        with pytest.raises(Invalid):
            clean({"notify": wrong}, SENSORS)


def test_the_first_arrival_disarms_only_an_alarm_that_armed_by_itself():
    armed = {"state": "armed", "since": "2026-12-11T08:00:00+00:00"}
    assert arrival_disarms(armed, by_itself=True, was_inside=False, is_inside=True)
    assert arrival_disarms({"state": "pending", "since": armed["since"]}, by_itself=True, was_inside=False, is_inside=True)
    # armed at the keypad: the code still decides
    assert not arrival_disarms(armed, by_itself=False, was_inside=False, is_inside=True)
    # someone was already inside, or nobody came in
    assert not arrival_disarms(armed, by_itself=True, was_inside=True, is_inside=True)
    assert not arrival_disarms(armed, by_itself=True, was_inside=False, is_inside=False)
    # a triggered alarm still asks for the code
    assert not arrival_disarms({"state": "triggered", "since": armed["since"]}, by_itself=True, was_inside=False, is_inside=True)
