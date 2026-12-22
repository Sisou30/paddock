"""The notifications of the home besides the alarm: doorbell, someone seen, gate left open, low battery."""

from datetime import timedelta
from unittest.mock import patch

import pytest
from pytest_homeassistant_custom_component.common import async_fire_time_changed, async_mock_service

from homeassistant.core import HomeAssistant
from homeassistant.util import dt as dt_util

from custom_components.paddock.notices_model import MESSAGES, available, clean, notice
from custom_components.paddock.automations_model import Invalid

from .test_automations import CONFIG, paddock  # noqa: F401 - the fixture

HOME = {
    **CONFIG,
    "locale": "fr",
    "home": {
        "gate": {"entity": "cover.gate", "name": "Portail", "alertAfterMinutes": 10},
        "alerts": {"batteries": ["sensor.door_battery"], "batteryLow": 15},
    },
    "cameras": {
        "list": [{"entity": "camera.front", "name": "Entrée", "person": "binary_sensor.front_person"}, {"entity": "camera.garden", "name": "Jardin"}],
        "doorbell": {"event": "event.ring", "camera": "camera.front"},
    },
}
PHONE = "mobile_app_pixel_de_sam"


@pytest.fixture
async def home(hass: HomeAssistant, paddock, freezer):  # noqa: F811
    hass.states.async_set("event.ring", "2026-12-01T10:00:00+00:00")
    hass.states.async_set("binary_sensor.front_person", "off")
    hass.states.async_set("cover.gate", "closed")
    hass.states.async_set("sensor.door_battery", "40", {"friendly_name": "Porte d'entrée Batterie"})
    with patch("custom_components.paddock._read", return_value=HOME):
        yield


async def ask(client, kind, **more):
    await client.send_json_auto_id({"type": f"paddock/notices/{kind}", **more})
    return await client.receive_json()


async def later(hass, freezer, **delta):
    moment = dt_util.utcnow() + timedelta(**delta)
    freezer.move_to(moment)
    async_fire_time_changed(hass, moment)
    await hass.async_block_till_done()


def test_what_a_home_can_tell_and_the_words():
    assert available(HOME) == ["doorbell", "person", "gate", "battery"]
    assert available({"cameras": {"list": [{"entity": "camera.x"}]}}) == []
    assert clean({"phones": [PHONE], "kinds": ["gate", "doorbell"]}) == {"phones": [PHONE], "kinds": ["doorbell", "gate"]}
    with pytest.raises(Invalid):
        clean({"phones": ["send_message"]})
    with pytest.raises(Invalid):
        clean({"kinds": ["everything"]})
    bell = notice("doorbell", "fr", "camera.front")
    assert bell["title"] == "Sonnette" and bell["data"]["camera"] == "camera.front"
    assert bell["data"]["push"]["interruption-level"] == "time-sensitive"
    # every language says every kind, with the same blanks
    for texts in MESSAGES.values():
        assert set(texts) == set(MESSAGES["en"])
        for kind, (title, message) in texts.items():
            assert {f for f in ("{where}", "{gate}", "{n}", "{name}") if f in title + message} == {
                f for f in ("{where}", "{gate}", "{n}", "{name}") if f in "".join(MESSAGES["en"][kind])
            }


async def test_nothing_is_told_until_a_phone_is_chosen(hass: HomeAssistant, hass_ws_client, home):
    phone = async_mock_service(hass, "notify", PHONE)
    client = await hass_ws_client(hass)
    view = (await ask(client, "get"))["result"]
    assert view["settings"] == {"phones": [], "kinds": ["doorbell", "person", "gate", "battery"]}
    assert view["kinds"] == ["doorbell", "person", "gate", "battery"]
    assert {"service": PHONE, "name": "Pixel de sam"} in view["notifiers"]
    hass.states.async_set("event.ring", "2026-12-01T10:05:00+00:00")
    await hass.async_block_till_done()
    assert phone == []


async def test_the_doorbell_and_someone_seen_once_in_a_while(hass: HomeAssistant, hass_ws_client, home, freezer):
    phone = async_mock_service(hass, "notify", PHONE)
    client = await hass_ws_client(hass)
    assert (await ask(client, "save", settings={"phones": [PHONE], "kinds": ["doorbell", "person"]}))["success"]

    hass.states.async_set("event.ring", "2026-12-01T10:05:00+00:00")
    await hass.async_block_till_done()
    assert phone[-1].data["title"] == "Sonnette" and phone[-1].data["data"]["entity_id"] == "camera.front"
    # the doorbell going away and coming back is no ring
    hass.states.async_set("event.ring", "unavailable")
    hass.states.async_set("event.ring", "2026-12-01T10:05:00+00:00")
    await hass.async_block_till_done()
    assert len(phone) == 1
    # rung again and again: once in 30 seconds
    hass.states.async_set("event.ring", "2026-12-01T10:05:05+00:00")
    await hass.async_block_till_done()
    assert len(phone) == 1
    await later(hass, freezer, seconds=31)
    hass.states.async_set("event.ring", "2026-12-01T10:05:40+00:00")
    await hass.async_block_till_done()
    assert len(phone) == 2
    phone.clear()

    hass.states.async_set("binary_sensor.front_person", "on")
    await hass.async_block_till_done()
    assert phone[-1].data["title"] == "Entrée" and phone[-1].data["message"] == "Personne détectée"
    hass.states.async_set("binary_sensor.front_person", "off")
    hass.states.async_set("binary_sensor.front_person", "on")
    await hass.async_block_till_done()
    assert len(phone) == 1   # quiet for a while
    await later(hass, freezer, minutes=11)
    hass.states.async_set("binary_sensor.front_person", "off")
    hass.states.async_set("binary_sensor.front_person", "on")
    await hass.async_block_till_done()
    assert len(phone) == 2


async def test_the_gate_left_open_and_a_battery_going_low(hass: HomeAssistant, hass_ws_client, home, freezer):
    phone = async_mock_service(hass, "notify", PHONE)
    client = await hass_ws_client(hass)
    assert (await ask(client, "save", settings={"phones": [PHONE], "kinds": ["gate", "battery"]}))["success"]

    # closed again in time: nothing
    hass.states.async_set("cover.gate", "open")
    await hass.async_block_till_done()
    await later(hass, freezer, minutes=5)
    hass.states.async_set("cover.gate", "closed")
    await hass.async_block_till_done()
    await later(hass, freezer, minutes=10)
    assert phone == []
    hass.states.async_set("cover.gate", "open")
    await hass.async_block_till_done()
    await later(hass, freezer, minutes=11)
    assert phone[-1].data["message"] == "Portail : ouvert depuis 11 min."   # the timer fired late in this test: the real time is told

    hass.states.async_set("sensor.door_battery", "12", {"friendly_name": "Porte d'entrée Batterie"})
    await hass.async_block_till_done()
    assert phone[-1].data["title"] == "Pile faible" and phone[-1].data["message"] == "Porte d'entrée : 12 %"
    # once: not again at the next reading
    hass.states.async_set("sensor.door_battery", "11", {"friendly_name": "Porte d'entrée Batterie"})
    await hass.async_block_till_done()
    assert len(phone) == 2


async def test_a_test_message(hass: HomeAssistant, hass_ws_client, home):
    phone = async_mock_service(hass, "notify", PHONE)
    client = await hass_ws_client(hass)
    assert (await ask(client, "test", phones=[PHONE]))["success"]
    await hass.async_block_till_done()
    assert phone[-1].data["message"].startswith("Les notifications de la maison")
    assert (await ask(client, "test", phones=["persistent_notification"]))["error"]["message"] == "notify"


async def test_a_home_running_wild_tells_a_phone_30_times_an_hour_but_the_alarm_always(hass: HomeAssistant, hass_ws_client, home, freezer):
    from custom_components.paddock.alarm_model import notification
    from custom_components.paddock.push import async_tell

    phone = async_mock_service(hass, "notify", PHONE)
    for _ in range(35):
        await async_tell(hass, [PHONE], notice("battery", "fr", name="x", n=5))
    await hass.async_block_till_done()
    assert len(phone) == 30
    await async_tell(hass, [PHONE], notification("triggered", "fr", "Salon"))
    await hass.async_block_till_done()
    assert len(phone) == 31
    await later(hass, freezer, minutes=61)
    await async_tell(hass, [PHONE], notice("battery", "fr", name="x", n=5))
    await hass.async_block_till_done()
    assert len(phone) == 32
