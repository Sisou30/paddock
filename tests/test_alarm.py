"""The alarm inside a real (test) Home Assistant: storage, sensors, delays, websocket commands."""

import asyncio
from datetime import timedelta
from unittest.mock import patch

import pytest
from pytest_homeassistant_custom_component.common import async_capture_events, async_fire_time_changed, async_mock_service

from homeassistant.core import HomeAssistant
from homeassistant.util import dt as dt_util

from .test_automations import SENSOR_HOME, paddock  # noqa: F401 - the fixture

PERSON = "binary_sensor.front_door_person"
ROOM = "binary_sensor.living_room_presence"


@pytest.fixture
async def home(hass: HomeAssistant, paddock, freezer):  # noqa: F811
    """The fictional home with a presence detector and a camera's person sensor; the clock is frozen."""
    hass.states.async_set(ROOM, "off")
    hass.states.async_set(PERSON, "off")
    # the home zone Home Assistant always has (the zone integration is not loaded in tests)
    hass.states.async_set("zone.home", "1", {"latitude": hass.config.latitude, "longitude": hass.config.longitude, "radius": 100, "friendly_name": "Home"})
    with patch("custom_components.paddock._read", return_value=SENSOR_HOME):
        yield


async def ask(client, kind, **more):
    await client.send_json_auto_id({"type": f"paddock/alarm/{kind}", **more})
    return await client.receive_json()


async def subscribe(client):
    answer = await ask(client, "subscribe")
    assert answer["success"]
    return (await client.receive_json())["event"]


async def later(hass, freezer, **delta):
    moment = dt_util.utcnow() + timedelta(**delta)
    freezer.move_to(moment)
    async_fire_time_changed(hass, moment)
    await hass.async_block_till_done()


def state(hass):
    return hass.data["paddock"]["alarm"].state["state"]


async def test_it_starts_disarmed_as_a_trial_and_never_shows_a_code(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    view = await subscribe(client)
    assert view["state"]["state"] == "disarmed"
    assert view["settings"] == {
        "sensors": [],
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
    assert view["has_code"] is False and view["locked_until"] is None

    # the change is pushed to the screens, then the command is answered
    await client.send_json_auto_id({"type": "paddock/alarm/set_code", "code": "4321"})
    view = (await client.receive_json())["event"]
    assert (await client.receive_json())["success"]
    assert view["has_code"] is True
    # quoted: the four digits alone turn up by chance in a time written to the microsecond
    assert "'4321'" not in str(view) and "hash" not in str(view)


async def test_its_state_is_published_once_it_has_a_sensor(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    assert hass.states.get("paddock.alarm") is None
    assert (await ask(client, "save", settings={"sensors": [ROOM], "exit": 0}))["success"]
    assert hass.states.get("paddock.alarm").state == "disarmed"
    assert (await ask(client, "arm"))["success"]
    assert hass.states.get("paddock.alarm").state == "armed"


async def test_only_sensors_of_paddock_yaml_and_nothing_to_arm_without_one(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    assert (await ask(client, "save", settings={"sensors": ["binary_sensor.neighbour_door"]}))["error"] == {"code": "invalid_alarm", "message": "sensor"}
    assert (await ask(client, "arm"))["error"]["message"] == "sensors"
    saved = await ask(client, "save", settings={"sensors": [ROOM, PERSON], "exit": 60, "entry": 30})
    assert saved["result"]["settings"]["sensors"] == [ROOM, PERSON]


async def test_arm_leave_come_back_and_type_the_code(hass, hass_ws_client, home, freezer):
    events = async_capture_events(hass, "paddock_alarm")
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 60, "entry": 30, "duration": 3})
    await ask(client, "set_code", code="4321")

    assert (await ask(client, "arm"))["success"]
    assert state(hass) == "arming"
    # still leaving: the detector sees us, nothing happens
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    hass.states.async_set(ROOM, "off")
    await later(hass, freezer, seconds=61)
    assert state(hass) == "armed"

    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert state(hass) == "pending"
    assert hass.data["paddock"]["alarm"].state["sensor"] == ROOM

    # a wrong code changes nothing, the right one disarms
    assert (await ask(client, "disarm", code="0000"))["error"]["message"] == "code"
    assert (await ask(client, "disarm"))["error"]["message"] == "code"
    assert state(hass) == "pending"
    assert (await ask(client, "disarm", code="4321"))["success"]
    assert state(hass) == "disarmed"

    # nothing happens when the entry delay would have ended
    await later(hass, freezer, seconds=40)
    assert state(hass) == "disarmed"
    assert [e.data["state"] for e in events] == ["arming", "armed", "pending", "disarmed"]
    assert events[2].data == {"state": "pending", "before": "armed", "sensor": ROOM, "silent": True}
    log = [line["what"] for line in hass.data["paddock"]["alarm"].log]
    assert log == ["arming", "armed", "pending", "wrong_code", "wrong_code", "disarmed"]


async def test_nobody_types_the_code_it_goes_off_then_arms_again(hass, hass_ws_client, home, freezer):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM, PERSON], "exit": 0, "entry": 30, "duration": 3})
    await ask(client, "arm")
    assert state(hass) == "armed"

    hass.states.async_set(PERSON, "on")
    await hass.async_block_till_done()
    await later(hass, freezer, seconds=31)
    assert state(hass) == "triggered"
    assert hass.data["paddock"]["alarm"].state["sensor"] == PERSON
    await later(hass, freezer, minutes=3, seconds=1)
    assert state(hass) == "armed"
    assert [line["what"] for line in hass.data["paddock"]["alarm"].log][-3:] == ["pending", "triggered", "ended"]

    # and it is ready for the next one
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert state(hass) == "pending"


async def test_a_sensor_that_stops_answering_detects_nothing(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0})
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    await ask(client, "arm")
    # it was already detecting when the alarm was armed, drops off the network and comes back
    hass.states.async_set(ROOM, "unavailable")
    await hass.async_block_till_done()
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert state(hass) == "armed"


async def test_settings_cannot_be_emptied_while_armed(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0})
    await ask(client, "arm")
    assert (await ask(client, "save", settings={"sensors": []}))["error"]["message"] == "armed"
    assert hass.data["paddock"]["alarm"].settings["sensors"] == [ROOM]


async def test_five_wrong_codes_lock_the_keypad(hass, hass_ws_client, home, freezer):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0})
    await ask(client, "set_code", code="4321")
    await ask(client, "arm")
    for _ in range(5):
        assert (await ask(client, "disarm", code="1111"))["error"]["message"] == "code"
    # even the right code waits now
    assert (await ask(client, "disarm", code="4321"))["error"]["message"] == "locked"
    assert hass.data["paddock"]["alarm"].view()["locked_until"] is not None
    await later(hass, freezer, seconds=61)
    assert (await ask(client, "disarm", code="4321"))["success"]
    assert state(hass) == "disarmed"


async def test_the_code_in_place_is_asked_to_change_or_remove_it(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    assert (await ask(client, "set_code", code="12"))["error"]["message"] == "format"
    assert (await ask(client, "set_code", code="4321"))["success"]
    assert (await ask(client, "set_code", code="9999"))["error"]["message"] == "code"
    assert (await ask(client, "set_code", code="9999", current="4321"))["success"]
    assert (await ask(client, "set_code", code="", current="9999"))["success"]
    assert hass.data["paddock"]["alarm"].view()["has_code"] is False


async def test_it_arms_by_itself_when_everyone_has_left(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    # the fictional home has two people; one is already away
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"
    assert [line["what"] for line in hass.data["paddock"]["alarm"].log][-2:] == ["auto", "armed"]
    # off by default: the first one back does not disarm it, the code does
    hass.states.async_set("person.alex", "home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"


async def test_with_auto_disarm_the_first_one_back_disarms_an_alarm_armed_by_itself(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True, "auto_disarm": True})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"
    hass.states.async_set("person.alex", "home")
    await hass.async_block_till_done()
    assert state(hass) == "disarmed"


async def test_one_imprecise_position_far_from_home_does_not_disarm_it(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True, "auto_disarm": True})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"

    def alex(metres, accuracy):
        return {"latitude": hass.config.latitude + metres / 111_195, "longitude": hass.config.longitude, "gps_accuracy": accuracy}

    # 150 m from the 100 m zone with an accuracy of 120 m: it could be inside, but it is not certain
    hass.states.async_set("person.alex", "not_home", alex(150, 120))
    await hass.async_block_till_done()
    assert state(hass) == "armed"
    # a precise fix inside the zone: now it is certain
    hass.states.async_set("person.alex", "home", alex(20, 10))
    await hass.async_block_till_done()
    assert state(hass) == "disarmed"


async def test_the_arrival_is_in_the_history_and_told_to_the_phones(hass, hass_ws_client, home):
    phone = async_mock_service(hass, "notify", "mobile_app_pixel_de_sam")
    hass.states.async_set("person.alex", "home", {"friendly_name": "Alex"})
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True, "auto_disarm": True, "notify": ["mobile_app_pixel_de_sam"]})
    hass.states.async_set("person.alex", "not_home", {"friendly_name": "Alex"})
    await hass.async_block_till_done()
    assert state(hass) == "armed"
    hass.states.async_set("person.alex", "home", {"friendly_name": "Alex"})
    await hass.async_block_till_done()
    assert state(hass) == "disarmed"
    log = hass.data["paddock"]["alarm"].log
    assert [line["what"] for line in log][-2:] == ["auto_disarm", "disarmed"]
    assert log[-2]["sensor"] == "person.alex"
    # the alert leaves the phones, then the news arrives: Alex came home
    assert phone[-1].data["title"] == "Alarm disarmed"
    assert phone[-1].data["message"] == "Alex came home: it disarmed by itself."


async def test_arming_by_itself_names_the_window_left_open(hass, hass_ws_client, home):
    phone = async_mock_service(hass, "notify", "mobile_app_pixel_de_sam")
    hass.states.async_set(ROOM, "on", {"device_class": "window", "friendly_name": "Kitchen window"})
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True, "notify": ["mobile_app_pixel_de_sam"]})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"
    assert phone[-1].data["title"] == "Alarm armed · left open"
    assert "Kitchen window" in phone[-1].data["message"]


async def test_the_option_does_nothing_without_arming_by_itself(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    view = (await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_disarm": True}))["result"]
    assert view["settings"]["auto_disarm"] is False


async def test_one_armed_at_the_keypad_stays_armed_when_someone_comes_back(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True})
    # armed by hand: the arrival does not disarm it, the code does
    await ask(client, "arm")
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    hass.states.async_set("person.alex", "home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"


async def test_a_wider_zone_drawn_on_the_map_keeps_it_disarmed_in_the_street(hass, hass_ws_client, home):
    centre = {"latitude": hass.config.latitude, "longitude": hass.config.longitude}
    hass.states.async_set("zone.street", "0", {**centre, "radius": 500, "friendly_name": "Street"})
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True, "zone": "zone.street"})

    def alex(metres):
        return {"latitude": hass.config.latitude + metres / 111_195, "longitude": hass.config.longitude, "gps_accuracy": 10}

    # out of the house, still in the street: nothing
    hass.states.async_set("person.alex", "not_home", alex(300))
    await hass.async_block_till_done()
    assert state(hass) == "disarmed"
    # out of the street: armed
    hass.states.async_set("person.alex", "not_home", alex(800))
    await hass.async_block_till_done()
    assert state(hass) == "armed"


async def test_someone_who_cannot_be_placed_keeps_it_from_arming_unless_told(hass, hass_ws_client, home):
    hass.states.async_set("person.sam", "unknown")
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "disarmed"
    assert hass.data["paddock"]["alarm"].log[-1]["what"] == "auto_blocked"

    # told to count only the people it can place
    hass.states.async_set("person.alex", "home")
    await hass.async_block_till_done()
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "auto_arm": True, "ignore_untracked": True})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "armed"


async def test_it_does_not_arm_by_itself_unless_asked(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0})
    hass.states.async_set("person.alex", "not_home")
    await hass.async_block_till_done()
    assert state(hass) == "disarmed"


async def test_an_armed_alarm_survives_a_restart(hass, hass_ws_client, home, paddock, hass_storage, freezer):  # noqa: F811
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "entry": 30})
    await ask(client, "set_code", code="4321")
    await ask(client, "arm")
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert state(hass) == "pending"
    alarm = hass.data["paddock"]["alarm"]
    await alarm._store.async_save({"settings": alarm.settings, "code": alarm._code, "state": alarm.state, "log": alarm.log})
    stored = hass_storage["paddock.alarm"]
    # only its salted hash; quoted, as the digits alone turn up by chance in a hash or a time
    assert set(stored["data"]["code"]) == {"salt", "hash"} and "'4321'" not in str(stored)

    assert await hass.config_entries.async_unload(paddock.entry_id)
    # Home Assistant comes back a minute later: the entry delay ran out meanwhile
    freezer.move_to(dt_util.utcnow() + timedelta(minutes=1))
    assert await hass.config_entries.async_setup(paddock.entry_id)
    await hass.async_block_till_done()
    assert state(hass) == "triggered"
    assert hass.data["paddock"]["alarm"].view()["has_code"] is True


async def test_no_alarm_once_paddock_yaml_turns_automations_off(hass, hass_ws_client, home):
    client = await hass_ws_client(hass)
    with patch("custom_components.paddock._read", return_value={**SENSOR_HOME, "automations": {"enabled": False}}):
        assert (await ask(client, "save", settings={"sensors": [ROOM]}))["error"]["message"] == "disabled"
        assert (await ask(client, "arm"))["error"]["message"] == "disabled"


async def test_wrong_codes_sent_all_at_once_still_lock_after_five(hass, hass_ws_client, home, freezer):
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0})
    await ask(client, "set_code", code="4321")
    await ask(client, "arm")
    alarm = hass.data["paddock"]["alarm"]
    # ten attempts at the same moment: each waits for the one before, so exactly five are tried
    results = await asyncio.gather(*(alarm._ask("1111") for _ in range(10)), return_exceptions=True)
    assert [str(r) for r in results] == ["code"] * 5 + ["locked"] * 5
    assert alarm._tries == 5


async def test_the_lock_survives_a_restart(hass, hass_ws_client, home, paddock, hass_storage, freezer):  # noqa: F811
    client = await hass_ws_client(hass)
    await ask(client, "save", settings={"sensors": [ROOM], "exit": 0})
    await ask(client, "set_code", code="4321")
    await ask(client, "arm")
    for _ in range(5):
        await ask(client, "disarm", code="1111")
    alarm = hass.data["paddock"]["alarm"]
    await alarm._store.async_save(alarm._saved())

    assert await hass.config_entries.async_unload(paddock.entry_id)
    assert await hass.config_entries.async_setup(paddock.entry_id)
    await hass.async_block_till_done()
    assert (await ask(client, "disarm", code="4321"))["error"]["message"] == "locked"


async def test_the_chosen_phones_are_told_and_the_alert_leaves_them_once_disarmed(hass, hass_ws_client, home, freezer):
    phone = async_mock_service(hass, "notify", "mobile_app_pixel_de_sam")
    other = async_mock_service(hass, "notify", "mobile_app_ipad")
    client = await hass_ws_client(hass)
    hass.states.async_set(ROOM, "off", {"friendly_name": "Living room presence"})
    view = (await ask(client, "save", settings={"sensors": [ROOM], "exit": 0, "entry": 30, "notify": ["mobile_app_pixel_de_sam"]}))["result"]
    # the phones of the Home Assistant app, named as it names them
    assert view["notifiers"] == [{"service": "mobile_app_ipad", "name": "Ipad"}, {"service": "mobile_app_pixel_de_sam", "name": "Pixel de sam"}]
    assert (await ask(client, "arm"))["success"]

    hass.states.async_set(ROOM, "on", {"friendly_name": "Living room presence"})
    await hass.async_block_till_done()
    assert len(phone) == 1 and not other
    told = phone[0].data
    # paddock.yaml of the tests is in English; a trial says so
    assert told["title"] == "Trial · Alarm: detection"
    assert told["message"].startswith("Living room presence. It goes off in 30 s")
    assert told["data"]["push"] == {"interruption-level": "time-sensitive"} and told["data"]["tag"] == "paddock-alarm"

    await later(hass, freezer, seconds=31)
    assert phone[-1].data["title"] == "Trial · Alarm went off"
    assert (await ask(client, "disarm"))["success"]
    await hass.async_block_till_done()
    assert phone[-1].data == {"message": "clear_notification", "data": {"tag": "paddock-alarm"}}
    assert not other


async def test_only_phones_of_the_home_assistant_app_and_a_test_message(hass, hass_ws_client, home):
    phone = async_mock_service(hass, "notify", "mobile_app_pixel_de_sam")
    client = await hass_ws_client(hass)
    # never another service, even of the notify domain
    assert (await ask(client, "save", settings={"notify": ["send_message"]}))["error"]["message"] == "notify"
    assert (await ask(client, "test_notify", notify=["persistent_notification"]))["error"]["message"] == "notify"
    assert (await ask(client, "test_notify", notify=["mobile_app_pixel_de_sam"]))["success"]
    await hass.async_block_till_done()
    assert phone[0].data["message"] == "The alarm's alerts will arrive on this phone."
    # a phone removed since is skipped, not an error
    assert (await ask(client, "test_notify", notify=["mobile_app_gone"]))["success"]
