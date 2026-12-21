"""The rules of automations, without Home Assistant."""

import pytest

from datetime import datetime, timedelta, timezone

from custom_components.paddock.automations_model import (
    Invalid,
    allowed_entities,
    allowed_sensors,
    clean,
    conditions_met,
    enabled,
    delays,
    device_states,
    running_actions,
    people,
    presence_event,
    runs_on,
    sensor_event,
    service_calls,
    started_since,
    watched_entities,
)

CONFIG = {
    "home": {"gate": {"entity": "cover.garage_door"}, "cinema": {"amplifier": "switch.amplifier"}},
    "lighting": {"lights": [{"entity": "light.living_room"}], "scenes": [{"entity": "scene.relax"}]},
    "covers": [{"entity": "cover.living_room"}, {"entity": "cover.bedroom"}],
    "outdoor": {"poolDevice": {"entity": "switch.pool_pump"}, "devices": [{"entity": "switch.garden_lights"}]},
    "people": [{"name": "Alex", "entity": "person.alex"}, {"name": "Sam", "entity": "person.sam"}],
}
ALLOWED = allowed_entities(CONFIG)


def automation(**changes):
    return {"name": "Pool pump", "trigger": {"type": "time", "at": "06:00"}, "actions": [{"entity": "switch.pool_pump", "do": "on"}], **changes}


def test_only_devices_of_paddock_yaml_are_allowed():
    assert ALLOWED["switch.pool_pump"] == {"on", "off"}
    assert ALLOWED["cover.living_room"] == {"open", "close", "position"}
    assert ALLOWED["scene.relax"] == {"scene"}
    assert "lock.front_door" not in ALLOWED
    assert allowed_entities(None) == {}


def test_the_gate_can_be_closed_but_never_opened():
    assert ALLOWED["cover.garage_door"] == {"close"}
    with pytest.raises(Invalid, match="device"):
        clean(automation(actions=[{"entity": "cover.garage_door", "do": "open"}]), ALLOWED)


GATES = {
    "home": {
        "gates": [
            {"name": "Garage", "type": "garage", "command": "cover.garage_door"},
            {"name": "Gate", "type": "portail", "command": "switch.gate_pulse"},
            {"name": "Side gate", "type": "portail", "command": "script.open_side_gate"},
        ]
    },
    # the same switch is also listed as a plain device, and the garage door as a shutter: the gate rule wins
    "outdoor": {"devices": [{"entity": "switch.gate_pulse"}, {"entity": "switch.garden_lights"}]},
    "covers": [{"entity": "cover.garage_door"}, {"entity": "cover.bedroom"}],
}


def test_every_gate_of_home_gates_can_be_closed_never_opened():
    allowed = allowed_entities(GATES)
    assert allowed["cover.garage_door"] == {"close"}
    # one pulse of a switch, a script or a button opens a closed gate: never offered, whatever else lists it
    assert "switch.gate_pulse" not in allowed and "script.open_side_gate" not in allowed
    assert allowed["switch.garden_lights"] == {"on", "off"} and allowed["cover.bedroom"] == {"open", "close", "position"}
    with pytest.raises(Invalid, match="device"):
        clean(automation(actions=[{"entity": "switch.gate_pulse", "do": "on"}]), allowed)
    with pytest.raises(Invalid, match="device"):
        clean(automation(actions=[{"entity": "cover.garage_door", "do": "open"}]), allowed)
    assert clean(automation(actions=[{"entity": "cover.garage_door", "do": "close"}]), allowed)["actions"] == [{"entity": "cover.garage_door", "do": "close"}]


def test_clean_keeps_known_fields_and_gives_an_id():
    kept = clean(automation(extra="x", icon="valve"), ALLOWED)
    assert set(kept) == {"id", "name", "icon", "enabled", "trigger", "actions"}
    assert kept["enabled"] is True and kept["icon"] == "valve" and len(kept["id"]) == 12
    assert clean({**kept, "name": "Pump"}, ALLOWED)["id"] == kept["id"]


@pytest.mark.parametrize(
    ("changes", "code"),
    [
        ({"name": "  "}, "name"),
        ({"actions": []}, "actions"),
        ({"actions": [{"entity": "switch.unknown", "do": "on"}]}, "device"),
        ({"actions": [{"entity": "switch.pool_pump", "do": "open"}]}, "device"),
        ({"actions": [{"entity": "switch.pool_pump", "do": "on"}, {"entity": "switch.pool_pump", "do": "off"}]}, "actions"),
        ({"actions": [{"entity": "cover.bedroom", "do": "position", "value": 140}]}, "position"),
        ({"trigger": {"type": "time", "at": "6h"}}, "time"),
        ({"trigger": {"type": "time", "at": "06:00", "end": "06:00"}}, "end"),
        ({"trigger": {"type": "time", "at": "06:00", "days": [7]}}, "days"),
        ({"trigger": {"type": "sun", "event": "noon"}}, "trigger"),
        ({"trigger": {"type": "sun", "event": "sunset", "offset": 600}}, "offset"),
        ({"trigger": {"type": "presence", "event": "nobody"}}, "trigger"),
        ({"trigger": {"type": "webhook"}}, "trigger"),
        ({"conditions": "night"}, "conditions"),
        ({"conditions": [{"type": "weather", "state": "rain"}]}, "conditions"),
        ({"conditions": [{"type": "presence", "state": "alone"}]}, "conditions"),
        ({"conditions": [{"type": "sun", "state": "day"}, {"type": "sun", "state": "night"}]}, "conditions"),
        ({"conditions": [{"type": "time", "after": "22:00", "before": "22:00"}]}, "condition"),
        ({"conditions": [{"type": "time", "after": "22h", "before": "06:00"}]}, "condition"),
        ({"conditions": [{"type": "device", "entity": "lock.front_door", "state": "on"}]}, "device"),
        ({"conditions": [{"type": "device", "entity": "cover.bedroom", "state": "on"}]}, "device"),
        ({"conditions": [{"type": "device", "entity": "scene.relax", "state": "on"}]}, "device"),
        ({"conditions": [{"type": "device", "entity": "light.living_room", "state": "on"}, {"type": "device", "entity": "light.living_room", "state": "off"}]}, "conditions"),
        ({"match": "most"}, "conditions"),
    ],
)
def test_clean_refuses(changes, code):
    with pytest.raises(Invalid, match=code):
        clean(automation(**changes), ALLOWED)


def test_triggers_are_normalised():
    assert clean(automation(trigger={"type": "manual", "at": "x"}), ALLOWED)["trigger"] == {"type": "manual"}
    assert clean(automation(trigger={"type": "time", "at": "06:00", "end": "08:00", "days": [4, 0, 0]}), ALLOWED)["trigger"] == {
        "type": "time", "at": "06:00", "end": "08:00", "days": [0, 4],
    }
    assert clean(automation(trigger={"type": "sun", "event": "sunset", "offset": 20, "days": []}), ALLOWED)["trigger"] == {
        "type": "sun", "event": "sunset", "offset": 20,
    }


def test_leaving_mode_groups_the_calls():
    actions = [
        {"entity": "cover.living_room", "do": "close"},
        {"entity": "cover.bedroom", "do": "position", "value": 20},
        {"entity": "light.living_room", "do": "off"},
        {"entity": "switch.garden_lights", "do": "off"},
        {"entity": "cover.garage_door", "do": "close"},
    ]
    assert service_calls(actions, ALLOWED) == [
        ("cover", "close_cover", {"entity_id": ["cover.living_room", "cover.garage_door"]}),
        ("homeassistant", "turn_off", {"entity_id": ["light.living_room", "switch.garden_lights"]}),
        ("cover", "set_cover_position", {"entity_id": "cover.bedroom", "position": 20}),
    ]


def test_the_end_of_a_range_reverses_on_and_off_only():
    actions = [{"entity": "switch.pool_pump", "do": "on"}, {"entity": "cover.bedroom", "do": "close"}, {"entity": "scene.relax", "do": "scene"}]
    assert service_calls(actions, ALLOWED, reverse=True) == [("homeassistant", "turn_off", {"entity_id": ["switch.pool_pump"]})]


def test_a_device_removed_from_paddock_yaml_is_skipped_when_running():
    actions = [{"entity": "switch.pool_pump", "do": "on"}, {"entity": "switch.garden_lights", "do": "on"}]
    assert service_calls(actions, {"switch.garden_lights": {"on", "off"}}) == [("homeassistant", "turn_on", {"entity_id": ["switch.garden_lights"]})]


def test_days():
    assert runs_on({"type": "time", "at": "06:00"}, 6)
    assert runs_on({"type": "time", "at": "06:00", "days": [0, 1]}, 1)
    assert not runs_on({"type": "time", "at": "06:00", "days": [0, 1]}, 5)


def test_presence():
    assert people(CONFIG) == ["person.alex", "person.sam"]
    assert presence_event(1, 0) == "everyone_left"
    assert presence_event(0, 1) == "someone_arrived"
    assert presence_event(2, 1) is None and presence_event(1, 2) is None and presence_event(0, 0) is None


NOBODY = {"type": "presence", "state": "nobody_home"}
SOMEONE = {"type": "presence", "state": "someone_home"}
NIGHT = {"type": "sun", "state": "night"}
EVENING = {"type": "time", "after": "17:00", "before": "23:00"}
OVERNIGHT = {"type": "time", "after": "22:00", "before": "06:00"}
SUNSET = {"type": "sun", "event": "sunset", "offset": 0}


def test_conditions_are_kept_in_order_with_nothing_else():
    kept = clean(automation(trigger=SUNSET, conditions=[{**EVENING, "extra": 1}, NOBODY]), ALLOWED)
    assert kept["conditions"] == [NOBODY, EVENING]
    # none: the automation is kept exactly as before conditions existed
    assert "conditions" not in clean(automation(conditions=[]), ALLOWED)


def test_conditions_the_trigger_has_no_use_for_are_dropped():
    assert clean(automation(trigger=SUNSET, conditions=[NIGHT, NOBODY]), ALLOWED)["conditions"] == [NOBODY]
    assert clean(automation(conditions=[EVENING, NIGHT]), ALLOWED)["conditions"] == [NIGHT]
    assert clean(automation(trigger={"type": "presence", "event": "someone_arrived"}, conditions=[SOMEONE, NIGHT]), ALLOWED)["conditions"] == [NIGHT]
    assert "conditions" not in clean(automation(trigger={"type": "manual"}, conditions=[NOBODY]), ALLOWED)


def test_every_condition_has_to_hold():
    noon, late = 12 * 60, 23 * 60 + 30
    assert conditions_met(None, None, None, noon)
    assert conditions_met([NOBODY], 0, True, noon) and not conditions_met([NOBODY], 1, True, noon)
    assert conditions_met([SOMEONE], 2, True, noon) and not conditions_met([SOMEONE], 0, True, noon)
    assert conditions_met([NIGHT], 0, False, noon) and not conditions_met([NIGHT], 0, True, noon)
    assert conditions_met([{"type": "sun", "state": "day"}], 0, True, noon)
    assert conditions_met([NOBODY, NIGHT], 0, False, late)
    assert not conditions_met([NOBODY, NIGHT], 0, True, late)
    assert not conditions_met([NOBODY, NIGHT], 1, False, late)


def test_a_window_can_go_through_midnight():
    assert conditions_met([EVENING], None, None, 17 * 60) and conditions_met([EVENING], None, None, 22 * 60 + 59)
    assert not conditions_met([EVENING], None, None, 23 * 60) and not conditions_met([EVENING], None, None, 16 * 60 + 59)
    assert conditions_met([OVERNIGHT], None, None, 23 * 60) and conditions_met([OVERNIGHT], None, None, 5 * 60 + 59)
    assert not conditions_met([OVERNIGHT], None, None, 6 * 60) and not conditions_met([OVERNIGHT], None, None, 12 * 60)


def test_what_cannot_be_known_does_not_hold():
    # nobody listed in paddock.yaml, a home without a position, a kind from a later version
    assert not conditions_met([NOBODY], None, True, 0)
    assert not conditions_met([SOMEONE], None, True, 0)
    assert not conditions_met([NIGHT], 0, None, 0)
    assert not conditions_met([{"type": "weather", "state": "rain"}], 0, True, 0)


def test_the_end_of_a_range_knows_whether_its_start_ran():
    zone = timezone(timedelta(hours=2))
    now = datetime(2026, 6, 2, 8, 0, tzinfo=zone)
    ran = lambda *clock: datetime(2026, 6, *clock, tzinfo=zone).astimezone(timezone.utc).isoformat()  # noqa: E731
    assert started_since(ran(2, 6, 0), "06:00", now)
    assert not started_since(ran(1, 6, 0), "06:00", now)
    assert not started_since(None, "06:00", now)
    assert not started_since("yesterday", "06:00", now)
    # 22:00 → 06:00: the start was yesterday evening
    morning = datetime(2026, 6, 2, 6, 0, tzinfo=zone)
    assert started_since(ran(1, 22, 0), "22:00", morning)
    assert not started_since(ran(1, 21, 0), "22:00", morning)


GARAGE_OPEN = {"type": "device", "entity": "cover.garage_door", "state": "open"}
LAMP_OFF = {"type": "device", "entity": "light.living_room", "state": "off"}


def test_a_condition_can_look_at_the_devices_of_paddock_yaml_only():
    assert device_states(ALLOWED["light.living_room"]) == ("on", "off")
    assert device_states(ALLOWED["cover.bedroom"]) == ("open", "closed")
    # the gate can only be closed by an automation, but whether it is open can be asked
    assert device_states(ALLOWED["cover.garage_door"]) == ("open", "closed")
    assert device_states(ALLOWED["scene.relax"]) == () and device_states(None) == ()

    kept = clean(automation(conditions=[LAMP_OFF, {**GARAGE_OPEN, "extra": 1}, NIGHT]), ALLOWED)
    assert kept["conditions"] == [NIGHT, LAMP_OFF, GARAGE_OPEN]
    # device conditions go with any trigger, except a button
    assert clean(automation(trigger=SUNSET, conditions=[GARAGE_OPEN]), ALLOWED)["conditions"] == [GARAGE_OPEN]
    assert "conditions" not in clean(automation(trigger={"type": "manual"}, conditions=[GARAGE_OPEN]), ALLOWED)


def test_too_many_devices_are_refused():
    config = {"lighting": {"lights": [{"entity": f"light.lamp_{n}"} for n in range(9)]}}
    lamps = [{"type": "device", "entity": f"light.lamp_{n}", "state": "on"} for n in range(9)]
    item = {"name": "Lamps", "trigger": {"type": "time", "at": "06:00"}, "actions": [{"entity": "light.lamp_0", "do": "off"}]}
    assert len(clean({**item, "conditions": lamps[:8]}, allowed_entities(config))["conditions"]) == 8
    with pytest.raises(Invalid, match="conditions"):
        clean({**item, "conditions": lamps}, allowed_entities(config))


def test_the_state_of_a_device():
    met = lambda condition, state: conditions_met([condition], None, None, 0, {} if state is None else {condition["entity"]: state})  # noqa: E731
    assert met(LAMP_OFF, "off") and not met(LAMP_OFF, "on")
    assert met(GARAGE_OPEN, "open") and met(GARAGE_OPEN, "opening") and met(GARAGE_OPEN, "closing") and not met(GARAGE_OPEN, "closed")
    closed = {**GARAGE_OPEN, "state": "closed"}
    assert met(closed, "closed") and not met(closed, "closing") and not met(closed, "open")
    # a device that does not answer, or that is not there, is in no state at all
    for condition in (LAMP_OFF, GARAGE_OPEN, closed):
        assert not met(condition, "unavailable") and not met(condition, "unknown") and not met(condition, None)


def test_one_condition_can_be_enough():
    states = {"cover.garage_door": "closed"}
    both = [NOBODY, GARAGE_OPEN]
    assert not conditions_met(both, 0, None, 0, states)
    assert conditions_met(both, 0, None, 0, states, any_is_enough=True)
    assert conditions_met(both, 1, None, 0, {"cover.garage_door": "open"}, any_is_enough=True)
    assert not conditions_met(both, 1, None, 0, states, any_is_enough=True)
    # nothing to check: it runs, whatever the mode
    assert conditions_met([], None, None, 0, any_is_enough=True)


def test_one_is_enough_is_only_kept_from_two_conditions():
    assert clean(automation(conditions=[NIGHT, LAMP_OFF], match="any"), ALLOWED)["match"] == "any"
    assert "match" not in clean(automation(conditions=[NIGHT, LAMP_OFF], match="all"), ALLOWED)
    assert "match" not in clean(automation(conditions=[NIGHT], match="any"), ALLOWED)
    # the time window goes away with a time trigger: one condition is left
    assert "match" not in clean(automation(conditions=[EVENING, LAMP_OFF], match="any"), ALLOWED)


def test_only_devices_still_in_paddock_yaml_are_looked_at():
    conditions = [NIGHT, LAMP_OFF, GARAGE_OPEN]
    assert watched_entities(conditions, ALLOWED) == ["light.living_room", "cover.garage_door"]
    assert watched_entities(conditions, allowed_entities({"lighting": {"lights": [{"entity": "light.living_room"}]}})) == ["light.living_room"]
    assert watched_entities(None, ALLOWED) == []


def test_automations_are_on_unless_paddock_yaml_turns_them_off():
    assert enabled(CONFIG)
    assert enabled(None)
    assert enabled({**CONFIG, "automations": {"enabled": True}})
    assert not enabled({**CONFIG, "automations": {"enabled": False}})


SENSOR_CONFIG = {
    **CONFIG,
    "lighting": {"lights": [{"entity": "light.living_room", "presence": "binary_sensor.living_room_presence"}], "scenes": [{"entity": "scene.relax"}]},
    "cameras": {"list": [{"entity": "camera.front_door", "person": "binary_sensor.front_door_person"}, {"entity": "camera.garden"}]},
    "automations": {"sensors": [{"entity": "binary_sensor.front_door", "name": "Front door"}, {"entity": "sensor.temperature", "name": "Not a detector"}]},
}
SENSORS = allowed_sensors(SENSOR_CONFIG)
PRESENCE = "binary_sensor.living_room_presence"


def test_only_sensors_named_in_paddock_yaml_can_be_used():
    assert SENSORS == {"binary_sensor.front_door", PRESENCE, "binary_sensor.front_door_person"}
    assert allowed_sensors(CONFIG) == set() and allowed_sensors(None) == set()


def test_a_sensor_can_start_an_automation():
    kept = clean(automation(trigger={"type": "sensor", "entity": PRESENCE, "event": "off", "for": 5, "days": [5, 6], "extra": 1}), ALLOWED, SENSORS)
    assert kept["trigger"] == {"type": "sensor", "entity": PRESENCE, "event": "off", "for": 5, "days": [5, 6]}
    # at once: no delay is kept
    assert clean(automation(trigger={"type": "sensor", "entity": PRESENCE, "event": "on", "for": 0}), ALLOWED, SENSORS)["trigger"] == {"type": "sensor", "entity": PRESENCE, "event": "on"}


@pytest.mark.parametrize(
    ("trigger", "code"),
    [
        ({"type": "sensor", "entity": "binary_sensor.neighbour", "event": "on"}, "sensor"),
        ({"type": "sensor", "entity": "sensor.temperature", "event": "on"}, "sensor"),
        ({"type": "sensor", "event": "on"}, "sensor"),
        ({"type": "sensor", "entity": PRESENCE, "event": "moving"}, "trigger"),
        ({"type": "sensor", "entity": PRESENCE, "event": "off", "for": 600}, "delay"),
        ({"type": "sensor", "entity": PRESENCE, "event": "off", "for": "5"}, "delay"),
    ],
)
def test_a_sensor_trigger_is_refused(trigger, code):
    with pytest.raises(Invalid, match=code):
        clean(automation(trigger=trigger), ALLOWED, SENSORS)
    # without the sensors of paddock.yaml, no sensor at all
    with pytest.raises(Invalid):
        clean(automation(trigger={"type": "sensor", "entity": PRESENCE, "event": "on"}), ALLOWED)


def test_a_sensor_can_be_a_condition():
    empty, seen = {"type": "sensor", "entity": PRESENCE, "state": "off"}, {"type": "sensor", "entity": "binary_sensor.front_door_person", "state": "on"}
    kept = clean(automation(conditions=[seen, {**empty, "extra": 1}, LAMP_OFF, NIGHT]), ALLOWED, SENSORS)
    assert kept["conditions"] == [NIGHT, LAMP_OFF, seen, empty]
    # an automation started by a sensor can ask about another one, and about itself (which says nothing, but is not refused)
    started = clean(automation(trigger={"type": "sensor", "entity": PRESENCE, "event": "on"}, conditions=[seen]), ALLOWED, SENSORS)
    assert started["conditions"] == [seen]
    for bad, code in (({**empty, "entity": "binary_sensor.neighbour"}, "sensor"), ({**empty, "state": "open"}, "sensor")):
        with pytest.raises(Invalid, match=code):
            clean(automation(conditions=[bad]), ALLOWED, SENSORS)
    with pytest.raises(Invalid, match="conditions"):
        clean(automation(conditions=[empty, {**empty, "state": "on"}]), ALLOWED, SENSORS)

    met = lambda condition, state: conditions_met([condition], None, None, 0, {} if state is None else {condition["entity"]: state})  # noqa: E731
    assert met(empty, "off") and not met(empty, "on")
    assert met(seen, "on") and not met(seen, "off")
    assert not met(empty, "unavailable") and not met(seen, "unknown") and not met(empty, None)
    assert watched_entities(kept["conditions"], ALLOWED, SENSORS) == ["light.living_room", "binary_sensor.front_door_person", PRESENCE]
    # taken out of paddock.yaml since: not looked at any more
    assert watched_entities(kept["conditions"], ALLOWED, {PRESENCE}) == ["light.living_room", PRESENCE]


def test_what_a_change_of_a_sensor_means():
    assert sensor_event("off", "on") == "on"
    assert sensor_event("on", "off") == "off"
    assert sensor_event("on", "on") is None
    # it stopped answering, or it is seen for the first time: no change to tell
    assert sensor_event("on", "unavailable") is None and sensor_event(None, "on") is None and sensor_event("off", None) is None


HEATED = {**CONFIG, "home": {**CONFIG["home"], "climate": {"entity": "climate.office", "name": "Office heating"}}}
HEATING = allowed_entities(HEATED)
OFFICE = "climate.office"


def test_the_thermostat_of_the_home_can_heat_follow_its_programme_or_stop():
    assert HEATING[OFFICE] == {"heat", "auto", "off"}
    assert OFFICE not in ALLOWED
    # a thermostat that is not a climate entity has no modes to set
    assert "switch.heater" not in allowed_entities({"home": {"climate": {"entity": "switch.heater"}}})
    # asked like a light: on or off
    assert device_states(HEATING[OFFICE]) == ("on", "off")


def test_heating_keeps_a_preset_or_a_temperature():
    def kept(action):
        return clean(automation(actions=[{"entity": OFFICE, **action}]), HEATING)["actions"][0]

    assert kept({"do": "heat"}) == {"entity": OFFICE, "do": "heat"}
    assert kept({"do": "heat", "preset": "comfort"}) == {"entity": OFFICE, "do": "heat", "preset": "comfort"}
    assert kept({"do": "heat", "value": 20.3}) == {"entity": OFFICE, "do": "heat", "value": 20.5}
    # nothing more is kept once it is switched off or left to its programme
    assert kept({"do": "off", "preset": "comfort", "value": 20}) == {"entity": OFFICE, "do": "off"}
    assert kept({"do": "auto", "value": 20}) == {"entity": OFFICE, "do": "auto"}


@pytest.mark.parametrize(
    "action, code",
    [
        ({"do": "on"}, "device"),
        ({"do": "heat", "value": 60}, "temperature"),
        ({"do": "heat", "value": "20"}, "temperature"),
        ({"do": "heat", "value": True}, "temperature"),
        ({"do": "heat", "preset": "comfort; rm"}, "preset"),
        ({"do": "heat", "preset": 3}, "preset"),
    ],
)
def test_heating_is_refused(action, code):
    with pytest.raises(Invalid, match=code):
        clean(automation(actions=[{"entity": OFFICE, **action}]), HEATING)
    # and a light cannot be asked to heat
    with pytest.raises(Invalid, match="device"):
        clean(automation(actions=[{"entity": "light.living_room", "do": "heat"}]), HEATING)


def test_heating_sets_the_mode_then_what_it_is_asked_for():
    assert service_calls([{"entity": OFFICE, "do": "heat", "preset": "comfort"}], HEATING) == [
        ("climate", "set_hvac_mode", {"entity_id": OFFICE, "hvac_mode": "heat"}),
        ("climate", "set_preset_mode", {"entity_id": OFFICE, "preset_mode": "comfort"}),
    ]
    assert service_calls([{"entity": OFFICE, "do": "heat", "value": 20.5}, {"entity": "light.living_room", "do": "on"}], HEATING) == [
        ("homeassistant", "turn_on", {"entity_id": ["light.living_room"]}),
        ("climate", "set_hvac_mode", {"entity_id": OFFICE, "hvac_mode": "heat"}),
        ("climate", "set_temperature", {"entity_id": OFFICE, "temperature": 20.5}),
    ]
    assert service_calls([{"entity": OFFICE, "do": "auto"}], HEATING) == [("climate", "set_hvac_mode", {"entity_id": OFFICE, "hvac_mode": "auto"})]
    assert service_calls([{"entity": OFFICE, "do": "off"}], HEATING) == [("climate", "set_hvac_mode", {"entity_id": OFFICE, "hvac_mode": "off"})]
    # taken out of paddock.yaml, it is left alone
    assert service_calls([{"entity": OFFICE, "do": "heat"}], ALLOWED) == []


def test_the_end_of_a_range_stops_the_heating_it_started_and_the_reverse():
    off = [("climate", "set_hvac_mode", {"entity_id": OFFICE, "hvac_mode": "off"})]
    assert service_calls([{"entity": OFFICE, "do": "heat", "preset": "comfort"}], HEATING, reverse=True) == off
    assert service_calls([{"entity": OFFICE, "do": "auto"}], HEATING, reverse=True) == off
    # stopped for a while, it heats again with the setting it has
    assert service_calls([{"entity": OFFICE, "do": "off"}], HEATING, reverse=True) == [("climate", "set_hvac_mode", {"entity_id": OFFICE, "hvac_mode": "heat"})]


def test_the_heating_is_on_in_any_mode_but_off():
    on = [{"type": "device", "entity": OFFICE, "state": "on"}]
    off = [{"type": "device", "entity": OFFICE, "state": "off"}]
    for state, expected in (("heat", True), ("auto", True), ("off", False), ("unavailable", False)):
        assert conditions_met(on, 1, True, 600, {OFFICE: state}) is expected
    assert conditions_met(off, 1, True, 600, {OFFICE: "off"}) is True
    assert conditions_met(off, 1, True, 600, {OFFICE: "heat"}) is False
    assert conditions_met(off, 1, True, 600, {OFFICE: "unavailable"}) is False


def test_off_after_is_kept_and_the_lights_it_turns_on_go_off_later():
    item = clean(automation(actions=[{"entity": "light.living_room", "do": "on"}], offAfter=5), ALLOWED)
    assert item["offAfter"] == 5
    assert running_actions(item) == [
        {"entity": "light.living_room", "do": "on"},
        {"entity": "light.living_room", "do": "off", "after": 5},
    ]
    assert service_calls(running_actions(item), ALLOWED) == [("homeassistant", "turn_on", {"entity_id": ["light.living_room"]})]
    assert service_calls(running_actions(item), ALLOWED, minutes=5) == [("homeassistant", "turn_off", {"entity_id": ["light.living_room"]})]
    assert delays(running_actions(item)) == [5]


def test_off_after_is_not_set_when_absent_and_is_not_undone_at_the_end_of_a_range():
    item = clean(automation(actions=[{"entity": "light.living_room", "do": "on"}]), ALLOWED)
    assert "offAfter" not in item and running_actions(item) == item["actions"]
    later = clean(automation(actions=[{"entity": "light.living_room", "do": "on"}], offAfter=5), ALLOWED)
    assert service_calls(running_actions(later), ALLOWED, reverse=True) == [("homeassistant", "turn_off", {"entity_id": ["light.living_room"]})]


@pytest.mark.parametrize("value", [0, 61, True, "5"])
def test_off_after_is_between_1_and_60_minutes(value):
    with pytest.raises(Invalid, match="offAfter"):
        clean(automation(actions=[{"entity": "light.living_room", "do": "on"}], offAfter=value), ALLOWED)
def test_a_dimmable_light_takes_a_brightness_and_a_switch_does_not():
    config = {
        "lighting": {
            "lights": [
                {"entity": "light.living_room"},
                {"entity": "light.hall", "dimmable": False},
                {"entity": "switch.lamp"},
            ]
        }
    }
    allowed = allowed_entities(config)
    assert allowed["light.living_room"] == {"on", "off", "brightness"}
    assert allowed["light.hall"] == {"on", "off"}
    assert allowed["switch.lamp"] == {"on", "off"}


def test_brightness_is_a_percentage_from_1_to_100():
    action = {"entity": "light.living_room", "do": "brightness", "value": 40}
    assert clean(automation(actions=[action]), ALLOWED)["actions"] == [action]
    for value in (0, 101, 40.5, True, None):
        with pytest.raises(Invalid, match="brightness"):
            clean(automation(actions=[{**action, "value": value}]), ALLOWED)


def test_brightness_sets_the_light_and_goes_off_at_the_end_of_a_range():
    actions = [{"entity": "light.living_room", "do": "brightness", "value": 30}]
    assert service_calls(actions, ALLOWED) == [("light", "turn_on", {"entity_id": "light.living_room", "brightness_pct": 30})]
    assert service_calls(actions, ALLOWED, reverse=True) == [("homeassistant", "turn_off", {"entity_id": ["light.living_room"]})]
