"""The integration inside a real (test) Home Assistant: storage, timers, websocket commands."""

from datetime import datetime, timedelta
import json
import re
from pathlib import Path
from unittest.mock import patch

import pytest
from pytest_homeassistant_custom_component.common import MockConfigEntry, async_fire_time_changed, async_mock_service

from homeassistant.auth.const import GROUP_ID_USER
from homeassistant.core import HomeAssistant
from homeassistant.util import dt as dt_util

from .test_automations_model import CONFIG

PUMP = {"name": "Pool pump", "icon": "valve", "trigger": {"type": "time", "at": "06:00", "end": "08:00"}, "actions": [{"entity": "switch.pool_pump", "do": "on"}]}
LEAVING = {
    "name": "Leaving",
    "trigger": {"type": "manual"},
    "actions": [{"entity": "cover.living_room", "do": "close"}, {"entity": "cover.bedroom", "do": "position", "value": 20}],
}


@pytest.fixture
async def paddock(hass: HomeAssistant):
    """Paddock set up with the fictional home as paddock.yaml."""
    hass.states.async_set("person.alex", "home")
    hass.states.async_set("person.sam", "not_home")
    with patch("custom_components.paddock._read", return_value=CONFIG):
        entry = MockConfigEntry(domain="paddock")
        entry.add_to_hass(hass)
        assert await hass.config_entries.async_setup(entry.entry_id)
        await hass.async_block_till_done()
        yield entry


async def save(client, item):
    await client.send_json_auto_id({"type": "paddock/automations/save", "item": item})
    return await client.receive_json()


async def test_subscribe_save_and_delete(hass, hass_ws_client, paddock):
    client = await hass_ws_client(hass)
    await client.send_json_auto_id({"type": "paddock/automations/subscribe"})
    assert (await client.receive_json())["success"]
    assert (await client.receive_json())["event"] == {"items": []}

    # every change is pushed to the subscribers, next to the answer of the command
    await client.send_json_auto_id({"type": "paddock/automations/save", "item": PUMP})
    messages = [await client.receive_json(), await client.receive_json()]
    saved = next(m["result"] for m in messages if "result" in m)
    assert saved["trigger"] == {"type": "time", "at": "06:00", "end": "08:00"}
    assert next(m["event"] for m in messages if "event" in m) == {"items": [saved]}

    await client.send_json_auto_id({"type": "paddock/automations/delete", "automation": saved["id"]})
    messages = [await client.receive_json(), await client.receive_json()]
    assert {"items": []} in [m.get("event") for m in messages]


async def test_a_device_outside_paddock_yaml_is_refused(hass, hass_ws_client, paddock):
    client = await hass_ws_client(hass)
    answer = await save(client, {**PUMP, "actions": [{"entity": "lock.front_door", "do": "on"}]})
    assert not answer["success"]
    assert answer["error"] == {"code": "invalid_automation", "message": "device"}


async def test_a_tablet_without_administrator_rights_can_run_a_mode(hass, hass_ws_client, hass_admin_user, paddock):
    hass_admin_user.groups = [await hass.auth.async_get_group(GROUP_ID_USER)]
    assert not hass_admin_user.is_admin
    close = async_mock_service(hass, "cover", "close_cover")
    position = async_mock_service(hass, "cover", "set_cover_position")
    client = await hass_ws_client(hass)
    saved = (await save(client, LEAVING))["result"]

    await client.send_json_auto_id({"type": "paddock/automations/run", "automation": saved["id"]})
    assert (await client.receive_json())["success"]
    await hass.async_block_till_done()

    assert close[0].data == {"entity_id": ["cover.living_room"]}
    assert position[0].data == {"entity_id": "cover.bedroom", "position": 20}
    assert "last_run" in hass.data["paddock"]["automations"].items[0]


async def test_time_range_switches_on_then_off(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 59, 30, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    await save(client, PUMP)

    for clock, expected in (((6, 0), (1, 0)), ((7, 0), (1, 0)), ((8, 0), (1, 1))):
        moment = datetime(2026, 6, 1, *clock, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(moment)
        async_fire_time_changed(hass, moment)
        await hass.async_block_till_done()
        assert (len(on), len(off)) == expected
    assert on[0].data == off[0].data == {"entity_id": ["switch.pool_pump"]}


async def test_days_and_switched_off_automations_do_not_run(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    monday = datetime(2026, 6, 1, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(monday.replace(hour=5))
    await save(client, {**PUMP, "trigger": {"type": "time", "at": "06:00", "days": [5, 6]}})
    await save(client, {**PUMP, "name": "Paused", "enabled": False})

    freezer.move_to(monday)
    async_fire_time_changed(hass, monday)
    await hass.async_block_till_done()
    assert on == []

    saturday = monday.replace(day=6)
    freezer.move_to(saturday)
    async_fire_time_changed(hass, saturday)
    await hass.async_block_till_done()
    assert len(on) == 1


async def test_nothing_is_saved_or_started_once_paddock_yaml_turns_them_off(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 59, 30, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    saved = (await save(client, PUMP))["result"]

    # paddock.yaml now says `automations: {enabled: false}`: no restart needed, it is read each time
    with patch("custom_components.paddock._read", return_value={**CONFIG, "automations": {"enabled": False}}):
        answer = await save(client, {**PUMP, "name": "Another"})
        assert answer["error"] == {"code": "invalid_automation", "message": "disabled"}

        await client.send_json_auto_id({"type": "paddock/automations/run", "automation": saved["id"]})
        assert (await client.receive_json())["error"]["code"] == "invalid_automation"

        six = datetime(2026, 6, 1, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(six)
        async_fire_time_changed(hass, six)
        await hass.async_block_till_done()
        assert on == []


async def test_a_range_started_before_they_were_turned_off_still_ends(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 59, 30, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    await save(client, PUMP)

    six = datetime(2026, 6, 1, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(six)
    async_fire_time_changed(hass, six)
    await hass.async_block_till_done()
    assert len(on) == 1

    # turned off at 7:00, in the middle of the range: the pump is still switched off at 8:00
    with patch("custom_components.paddock._read", return_value={**CONFIG, "automations": {"enabled": False}}):
        eight = datetime(2026, 6, 1, 8, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(eight)
        async_fire_time_changed(hass, eight)
        await hass.async_block_till_done()
        assert len(off) == 1

        # the next morning, nothing starts
        tomorrow = datetime(2026, 6, 2, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(tomorrow)
        async_fire_time_changed(hass, tomorrow)
        await hass.async_block_till_done()
        assert len(on) == 1


async def test_everyone_left_and_someone_arrived(hass, hass_ws_client, paddock):
    close = async_mock_service(hass, "cover", "close_cover")
    opened = async_mock_service(hass, "cover", "open_cover")
    client = await hass_ws_client(hass)
    await save(client, {"name": "Leaving", "trigger": {"type": "presence", "event": "everyone_left"}, "actions": [{"entity": "cover.living_room", "do": "close"}]})
    await save(client, {"name": "Back", "trigger": {"type": "presence", "event": "someone_arrived"}, "actions": [{"entity": "cover.living_room", "do": "open"}]})

    hass.states.async_set("person.sam", "home")      # two at home: nothing
    await hass.async_block_till_done()
    hass.states.async_set("person.alex", "not_home")  # one left: nothing
    await hass.async_block_till_done()
    assert (len(close), len(opened)) == (0, 0)

    hass.states.async_set("person.sam", "not_home")   # the last one leaves
    await hass.async_block_till_done()
    assert (len(close), len(opened)) == (1, 0)

    hass.states.async_set("person.alex", "home")      # the first one comes back
    await hass.async_block_till_done()
    assert (len(close), len(opened)) == (1, 1)


async def test_sunset_with_offset(hass, hass_ws_client, paddock, freezer):
    hass.config.latitude, hass.config.longitude = 48.85, 2.35
    close = async_mock_service(hass, "cover", "close_cover")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 12, 0, 0, tzinfo=dt_util.UTC))
    await save(client, {"name": "Evening", "trigger": {"type": "sun", "event": "sunset", "offset": 20}, "actions": [{"entity": "cover.bedroom", "do": "close"}]})

    from homeassistant.helpers.sun import get_astral_event_next

    sunset = get_astral_event_next(hass, "sunset", dt_util.utcnow())
    for minutes, expected in ((10, 0), (20, 1)):
        moment = sunset.replace(microsecond=0) + dt_util.dt.timedelta(minutes=minutes, seconds=1)
        freezer.move_to(moment)
        async_fire_time_changed(hass, moment)
        await hass.async_block_till_done()
        assert len(close) == expected


async def test_at_sunset_only_if_nobody_is_home(hass, hass_ws_client, paddock, freezer):
    hass.config.latitude, hass.config.longitude = 48.85, 2.35
    close = async_mock_service(hass, "cover", "close_cover")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 12, 0, 0, tzinfo=dt_util.UTC))
    saved = await save(
        client,
        {
            "name": "Away at dusk",
            "trigger": {"type": "sun", "event": "sunset", "offset": 0},
            "conditions": [{"type": "presence", "state": "nobody_home"}],
            "actions": [{"entity": "cover.bedroom", "do": "close"}],
        },
    )
    assert saved["result"]["conditions"] == [{"type": "presence", "state": "nobody_home"}]

    from homeassistant.helpers.sun import get_astral_event_next

    # Alex is home at the first sunset, everyone is out at the second
    for expected in (0, 1):
        sunset = get_astral_event_next(hass, "sunset", dt_util.utcnow()).replace(microsecond=0) + dt_util.dt.timedelta(seconds=1)
        freezer.move_to(sunset)
        async_fire_time_changed(hass, sunset)
        await hass.async_block_till_done()
        assert len(close) == expected
        hass.states.async_set("person.alex", "not_home")
        await hass.async_block_till_done()


async def test_someone_comes_back_only_at_night(hass, hass_ws_client, paddock, freezer):
    # the test home keeps its own position, the one its clock belongs to: day and night follow the local hours
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    hass.states.async_set("person.alex", "not_home")
    await save(
        client,
        {
            "name": "Welcome",
            "trigger": {"type": "presence", "event": "someone_arrived"},
            "conditions": [{"type": "sun", "state": "night"}, {"type": "time", "after": "17:00", "before": "02:00"}],
            "actions": [{"entity": "light.living_room", "do": "on"}],
        },
    )
    # noon in June: daylight · 23:30 local: dark, inside the window · 03:00: dark, outside the window
    for moment, expected in ((datetime(2026, 6, 1, 12, 0), 0), (datetime(2026, 6, 1, 23, 30), 1), (datetime(2026, 6, 2, 3, 0), 1)):
        freezer.move_to(moment.replace(tzinfo=dt_util.DEFAULT_TIME_ZONE))
        hass.states.async_set("person.alex", "home")
        await hass.async_block_till_done()
        assert len(on) == expected
        hass.states.async_set("person.alex", "not_home")
        await hass.async_block_till_done()


async def test_the_end_of_a_range_only_runs_when_its_start_ran(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    await save(client, {**PUMP, "conditions": [{"type": "presence", "state": "nobody_home"}]})

    async def at(day, hour):
        moment = datetime(2026, 6, day, hour, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(moment)
        async_fire_time_changed(hass, moment)
        await hass.async_block_till_done()

    # Monday: Alex is home, the pump is left alone at 6 and at 8
    await at(1, 6)
    await at(1, 8)
    assert (len(on), len(off)) == (0, 0)

    # Tuesday: everyone is out at 6; coming back at 7 does not stop the range from ending
    hass.states.async_set("person.alex", "not_home")
    await at(2, 6)
    hass.states.async_set("person.alex", "home")
    await at(2, 8)
    assert (len(on), len(off)) == (1, 1)

    # Wednesday: home again at 6, nothing; Tuesday's run does not count for Wednesday's end
    await at(3, 6)
    await at(3, 8)
    assert (len(on), len(off)) == (1, 1)


async def test_at_ten_only_if_the_garage_door_is_open(hass, hass_ws_client, paddock, freezer):
    close = async_mock_service(hass, "cover", "close_cover")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 21, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    saved = await save(
        client,
        {
            "name": "Garage at night",
            "trigger": {"type": "time", "at": "22:00"},
            "conditions": [{"type": "device", "entity": "cover.garage_door", "state": "open"}],
            "actions": [{"entity": "cover.garage_door", "do": "close"}],
        },
    )
    assert saved["success"]

    # closed, then not answering, then open
    for day, state, expected in ((1, "closed", 0), (2, "unavailable", 0), (3, "open", 1)):
        hass.states.async_set("cover.garage_door", state)
        moment = datetime(2026, 6, day, 22, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(moment)
        async_fire_time_changed(hass, moment)
        await hass.async_block_till_done()
        assert len(close) == expected


async def test_a_condition_cannot_look_outside_paddock_yaml(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    refused = await save(client, {**PUMP, "conditions": [{"type": "device", "entity": "lock.front_door", "state": "on"}]})
    assert refused["error"]["message"] == "device"

    # accepted while the lamp was in paddock.yaml; taken out of it since, its state is not read any more
    freezer.move_to(datetime(2026, 6, 1, 5, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    assert (await save(client, {**PUMP, "trigger": {"type": "time", "at": "06:00"}, "conditions": [{"type": "device", "entity": "light.living_room", "state": "on"}]}))["success"]
    hass.states.async_set("light.living_room", "on")
    without_lamp = {**CONFIG, "lighting": {"lights": [], "scenes": []}}
    for day, config, expected in ((1, without_lamp, 0), (2, CONFIG, 1)):
        moment = datetime(2026, 6, day, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(moment)
        with patch("custom_components.paddock._read", return_value=config):
            async_fire_time_changed(hass, moment)
            await hass.async_block_till_done()
        assert len(on) == expected


async def test_one_condition_out_of_two_is_enough_when_asked(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    conditions = [{"type": "presence", "state": "nobody_home"}, {"type": "device", "entity": "light.living_room", "state": "on"}]
    item = {**PUMP, "trigger": {"type": "time", "at": "06:00"}, "conditions": conditions}
    every = (await save(client, {**item, "name": "Every"}))["result"]
    one = (await save(client, {**item, "name": "One", "match": "any"}))["result"]
    assert "match" not in every and one["match"] == "any"

    # Alex is home and the lamp is on: one of the two conditions holds, so only "One" runs
    hass.states.async_set("light.living_room", "on")
    moment = datetime(2026, 6, 1, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(moment)
    async_fire_time_changed(hass, moment)
    await hass.async_block_till_done()
    assert len(on) == 1
    ran = {i["name"]: "last_run" in i for i in hass.data["paddock"]["automations"].items}
    assert ran == {"Every": False, "One": True}

    # an older interface pauses "One": its conditions and "one is enough" both stay
    older = {key: value for key, value in one.items() if key not in ("conditions", "match")}
    kept = (await save(client, {**older, "enabled": False}))["result"]
    assert kept["conditions"] == conditions and kept["match"] == "any"


SENSOR_HOME = {
    **CONFIG,
    "lighting": {"lights": [{"entity": "light.living_room", "presence": "binary_sensor.living_room_presence"}], "scenes": [{"entity": "scene.relax"}]},
    "cameras": {"list": [{"entity": "camera.front_door", "person": "binary_sensor.front_door_person"}]},
}
ROOM = "binary_sensor.living_room_presence"


@pytest.fixture
async def sensors(hass: HomeAssistant, paddock):
    """The same home, whose paddock.yaml also names a presence detector and a camera's person sensor."""
    hass.states.async_set(ROOM, "off")
    hass.states.async_set("binary_sensor.front_door_person", "off")
    with patch("custom_components.paddock._read", return_value=SENSOR_HOME):
        yield


async def test_a_presence_detector_switches_the_light_on_then_off_after_a_while(hass, hass_ws_client, sensors, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    start = datetime(2026, 6, 1, 20, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(start)
    lamp = [{"entity": "light.living_room", "do": "on"}]
    assert (await save(client, {"name": "Someone in", "trigger": {"type": "sensor", "entity": ROOM, "event": "on"}, "actions": lamp}))["success"]
    assert (await save(client, {"name": "Nobody for five minutes", "trigger": {"type": "sensor", "entity": ROOM, "event": "off", "for": 5}, "actions": [{"entity": "light.living_room", "do": "off"}]}))["success"]

    async def clock_reaches(minutes):
        # the test Home Assistant fires the delays that end before that moment, counted from the frozen clock
        async_fire_time_changed(hass, start + dt_util.dt.timedelta(minutes=minutes))
        await hass.async_block_till_done()

    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert (len(on), len(off)) == (1, 0)

    # empty for three minutes, then somebody again: the five minutes are forgotten, the light stays
    hass.states.async_set(ROOM, "off")
    await clock_reaches(3)
    hass.states.async_set(ROOM, "on")
    await clock_reaches(6)
    assert (len(on), len(off)) == (2, 0)

    # empty for good from 20:06: off five minutes later, not before
    freezer.move_to(start + dt_util.dt.timedelta(minutes=6))
    hass.states.async_set(ROOM, "off")
    await clock_reaches(10)
    assert len(off) == 0
    await clock_reaches(11.1)
    assert len(off) == 1


async def test_a_sensor_that_stops_answering_starts_nothing(hass, hass_ws_client, sensors):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    await save(client, {"name": "Someone in", "trigger": {"type": "sensor", "entity": ROOM, "event": "on"}, "actions": [{"entity": "light.living_room", "do": "on"}]})

    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert len(on) == 1
    # it drops off the network and comes back still detecting: nothing new happened
    hass.states.async_set(ROOM, "unavailable")
    await hass.async_block_till_done()
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert len(on) == 1
    # it comes back empty, then detects: that one is real
    hass.states.async_set(ROOM, "unavailable")
    hass.states.async_set(ROOM, "off")
    hass.states.async_set(ROOM, "on")
    await hass.async_block_till_done()
    assert len(on) == 2


async def test_a_sensor_as_a_condition_and_only_those_of_paddock_yaml(hass, hass_ws_client, sensors, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    refused = await save(client, {**PUMP, "trigger": {"type": "sensor", "entity": "binary_sensor.neighbour", "event": "on"}})
    assert refused["error"]["message"] == "sensor"
    refused = await save(client, {**PUMP, "conditions": [{"type": "sensor", "entity": "binary_sensor.neighbour", "state": "on"}]})
    assert refused["error"]["message"] == "sensor"

    # the pump at six, only if nobody is seen at the front door
    item = {**PUMP, "trigger": {"type": "time", "at": "06:00"}, "conditions": [{"type": "sensor", "entity": "binary_sensor.front_door_person", "state": "off"}]}
    assert (await save(client, item))["success"]
    for day, state, expected in ((1, "on", 0), (2, "unavailable", 0), (3, "off", 1)):
        hass.states.async_set("binary_sensor.front_door_person", state)
        moment = datetime(2026, 6, day, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
        freezer.move_to(moment)
        async_fire_time_changed(hass, moment)
        await hass.async_block_till_done()
        assert len(on) == expected


async def test_a_sensor_taken_out_of_paddock_yaml_no_longer_starts_anything(hass, hass_ws_client, sensors):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    client = await hass_ws_client(hass)
    await save(client, {"name": "Someone in", "trigger": {"type": "sensor", "entity": ROOM, "event": "on"}, "actions": [{"entity": "light.living_room", "do": "on"}]})
    with patch("custom_components.paddock._read", return_value=CONFIG):
        hass.states.async_set(ROOM, "on")
        await hass.async_block_till_done()
    assert on == []


async def test_an_older_interface_does_not_erase_conditions(hass, hass_ws_client, paddock):
    client = await hass_ws_client(hass)
    night = [{"type": "sun", "state": "night"}]
    saved = (await save(client, {**PUMP, "conditions": night}))["result"]

    # paused from an app that has never heard of conditions: it sends the automation without the field
    older = {key: value for key, value in saved.items() if key != "conditions"}
    assert (await save(client, {**older, "enabled": False}))["result"]["conditions"] == night
    # the interface of today always sends the field: an empty list removes them
    assert "conditions" not in (await save(client, {**saved, "conditions": []}))["result"]


async def test_a_mode_runs_whatever_the_conditions_say(hass, hass_ws_client, paddock):
    close = async_mock_service(hass, "cover", "close_cover")
    client = await hass_ws_client(hass)
    saved = (await save(client, {**LEAVING, "actions": [{"entity": "cover.living_room", "do": "close"}], "conditions": [{"type": "presence", "state": "nobody_home"}]}))["result"]
    assert "conditions" not in saved
    await client.send_json_auto_id({"type": "paddock/automations/run", "automation": saved["id"]})
    assert (await client.receive_json())["success"]
    await hass.async_block_till_done()
    assert len(close) == 1


async def test_automations_survive_a_restart(hass, hass_ws_client, paddock, hass_storage):
    saved = (await save(await hass_ws_client(hass), PUMP))["result"]
    manager = hass.data["paddock"]["automations"]
    await manager._store.async_save({"items": manager.items})
    assert hass_storage["paddock.automations"]["data"]["items"][0]["id"] == saved["id"]

    assert await hass.config_entries.async_unload(paddock.entry_id)
    with patch("custom_components.paddock._read", return_value=CONFIG):
        assert await hass.config_entries.async_setup(paddock.entry_id)
    assert [i["name"] for i in hass.data["paddock"]["automations"].items] == ["Pool pump"]


HEATED_HOME = {**CONFIG, "home": {**CONFIG["home"], "climate": {"entity": "climate.office", "name": "Office heating"}}}


async def test_on_wednesdays_the_office_is_heated_from_half_past_six(hass, hass_ws_client, paddock, freezer):
    modes = async_mock_service(hass, "climate", "set_hvac_mode")
    presets = async_mock_service(hass, "climate", "set_preset_mode")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 2, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    heating = {"name": "Office, Wednesday", "trigger": {"type": "time", "at": "06:30", "days": [2]}, "actions": [{"entity": "climate.office", "do": "heat", "preset": "comfort"}]}

    # the thermostat is not in paddock.yaml: refused
    assert (await save(client, heating))["error"]["message"] == "device"
    with patch("custom_components.paddock._read", return_value=HEATED_HOME):
        saved = await save(client, heating)
        assert saved["result"]["actions"] == [{"entity": "climate.office", "do": "heat", "preset": "comfort"}]

        # 2 June 2026 is a Tuesday: nothing; the 3rd is the Wednesday; nothing more on the Thursday
        for day, expected in ((2, 0), (3, 1), (4, 1)):
            moment = datetime(2026, 6, day, 6, 30, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
            freezer.move_to(moment)
            async_fire_time_changed(hass, moment)
            await hass.async_block_till_done()
            assert len(modes) == expected, moment
    assert modes[0].data == {"entity_id": "climate.office", "hvac_mode": "heat"}
    assert presets[0].data == {"entity_id": "climate.office", "preset_mode": "comfort"}


async def test_lights_switched_on_by_an_automation_go_off_after_its_delay(hass, hass_ws_client, paddock, freezer):
    on = async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    freezer.move_to(datetime(2026, 6, 1, 5, 59, 30, tzinfo=dt_util.DEFAULT_TIME_ZONE))
    hall = {"name": "Hall", "trigger": {"type": "time", "at": "06:00"}, "actions": [{"entity": "switch.pool_pump", "do": "on"}], "offAfter": 1}
    await save(client, hall)

    moment = datetime(2026, 6, 1, 6, 0, 0, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(moment)
    async_fire_time_changed(hass, moment)
    await hass.async_block_till_done()
    assert (len(on), len(off)) == (1, 0)

    later = moment + timedelta(seconds=60)
    freezer.move_to(later)
    async_fire_time_changed(hass, later)
    await hass.async_block_till_done()
    assert (len(on), len(off)) == (1, 1)
    assert off[0].data == {"entity_id": ["switch.pool_pump"]}


async def run(client, identifier):
    await client.send_json_auto_id({"type": "paddock/automations/run", "automation": identifier})
    return await client.receive_json()


async def clock_reaches(hass, freezer, moment):
    freezer.move_to(moment)
    async_fire_time_changed(hass, moment)
    await hass.async_block_till_done()


async def test_a_new_run_restarts_the_wait_before_the_lights_go_off(hass, hass_ws_client, paddock, freezer):
    async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    hall = (await save(client, {"name": "Hall", "trigger": {"type": "manual"}, "actions": [{"entity": "switch.pool_pump", "do": "on"}], "offAfter": 10}))["result"]
    first = datetime(2026, 6, 1, 0, 50, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(first)
    await run(client, hall["id"])
    # a second detection half a minute later: the light goes off 10 minutes after that one, not the first
    freezer.move_to(first + timedelta(seconds=30))
    await run(client, hall["id"])
    await clock_reaches(hass, freezer, first + timedelta(minutes=10, seconds=10))
    assert len(off) == 0
    await clock_reaches(hass, freezer, first + timedelta(minutes=10, seconds=40))
    assert len(off) == 1


async def test_saving_or_deleting_an_automation_does_not_cancel_its_switching_off(hass, hass_ws_client, paddock, freezer):
    async_mock_service(hass, "homeassistant", "turn_on")
    off = async_mock_service(hass, "homeassistant", "turn_off")
    client = await hass_ws_client(hass)
    hall = (await save(client, {"name": "Hall", "trigger": {"type": "manual"}, "actions": [{"entity": "switch.pool_pump", "do": "on"}], "offAfter": 1}))["result"]
    start = datetime(2026, 6, 1, 0, 50, tzinfo=dt_util.DEFAULT_TIME_ZONE)
    freezer.move_to(start)
    await run(client, hall["id"])
    # paused, then deleted, while the light is still on: it is switched off all the same
    freezer.move_to(start + timedelta(seconds=20))
    await save(client, {**hall, "enabled": False})
    freezer.move_to(start + timedelta(seconds=40))
    await client.send_json_auto_id({"type": "paddock/automations/delete", "automation": hall["id"]})
    await client.receive_json()
    await clock_reaches(hass, freezer, start + timedelta(minutes=1, seconds=5))
    assert len(off) == 1


async def test_an_older_interface_keeps_the_turn_off_delay_and_null_removes_it(hass, hass_ws_client, paddock):
    client = await hass_ws_client(hass)
    saved = (await save(client, {**PUMP, "offAfter": 5}))["result"]
    assert saved["offAfter"] == 5
    # an app that does not send the field keeps it
    older = {key: value for key, value in saved.items() if key != "offAfter"}
    assert (await save(client, {**older, "enabled": False}))["result"]["offAfter"] == 5
    # the interface sends null for "never"
    assert "offAfter" not in (await save(client, {**saved, "offAfter": None}))["result"]


async def test_screens_can_ask_which_version_of_the_integration_runs(hass, hass_ws_client, paddock):
    client = await hass_ws_client(hass)
    await client.send_json_auto_id({"type": "paddock/info"})
    answer = await client.receive_json()
    manifest = json.loads((Path(__file__).parents[1] / "custom_components/paddock/manifest.json").read_text())
    assert answer["success"] and answer["result"]["version"] == manifest["version"]


def test_the_screens_never_ask_for_a_newer_integration_than_this_one():
    """MIN_INTEGRATION of the screens (TypeScript and Swift) is at most the version of the integration beside them."""
    root = Path(__file__).parents[1]
    version = json.loads((root / "custom_components/paddock/manifest.json").read_text())["version"]
    wanted = [
        re.search(r"MIN_INTEGRATION = '([\d.]+)'", (root / "packages/core/src/domain/integration.ts").read_text()).group(1),
        re.search(r'minIntegration = "([\d.]+)"', (root / "apps/apple/Shared/HomeConfig.swift").read_text()).group(1),
    ]
    as_tuple = lambda v: tuple(int(p) for p in v.split("."))  # noqa: E731
    assert all(as_tuple(w) <= as_tuple(version) for w in wanted)
