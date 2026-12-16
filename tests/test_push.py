"""The iPhones of the Paddock app, told by the alarm through the push relay, encrypted for each phone."""

import base64
import json
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM
from pytest_homeassistant_custom_component.test_util.aiohttp import AiohttpClientMocker

from homeassistant.core import HomeAssistant

from custom_components.paddock.push import RELAY, message, seal

from .test_alarm import ROOM, ask, home  # noqa: F401 - the fixture
from .test_automations import paddock  # noqa: F401 - the fixture

SECRET = base64.b64encode(os.urandom(32)).decode()
DEVICE = "p." + "ab" * 32


def opened(blob: str, secret: str = SECRET) -> dict:
    raw = base64.b64decode(blob)
    return json.loads(AESGCM(base64.b64decode(secret)).decrypt(raw[:12], raw[12:], None))


async def register(client, **more):
    await client.send_json_auto_id(
        {"type": "paddock/push/register", "name": "iPhone de Sam", "device": DEVICE, "key": "k" * 43, "secret": SECRET, **more}
    )
    return await client.receive_json()


def test_sealed_for_one_phone_only():
    blob = seal(SECRET, {"t": "Alarme", "b": "Salon."})
    assert opened(blob) == {"t": "Alarme", "b": "Salon."}
    assert "Alarme" not in blob
    # a notification of the alarm: its texts, its slot, urgent when someone is needed
    sealed, urgent, tag = message({"title": "A", "message": "B", "data": {"tag": "paddock-alarm", "push": {"interruption-level": "time-sensitive"}}})
    assert sealed == {"t": "A", "b": "B", "tag": "paddock-alarm"} and urgent and tag == "paddock-alarm"


async def test_a_phone_registers_once_and_the_alarm_lists_it(hass: HomeAssistant, hass_ws_client, home):  # noqa: F811
    client = await hass_ws_client(hass)
    first = await register(client)
    assert first["success"]
    phone = first["result"]["id"]
    # again (each launch of the app): the same phone, even with a new relay device
    again = await register(client, phone=phone, device="p." + "cd" * 32)
    assert again["result"]["id"] == phone
    assert len(hass.data["paddock"]["push"].phones) == 1
    await client.send_json_auto_id({"type": "paddock/alarm/subscribe"})
    await client.receive_json()
    view = (await client.receive_json())["event"]
    mine = next(n for n in view["notifiers"] if n["service"] == f"paddock_{phone}")
    assert mine["name"].startswith("iPhone de Sam")
    # never the keys
    assert SECRET not in str(view) and "k" * 43 not in str(view)


async def test_bad_registrations_are_refused(hass: HomeAssistant, hass_ws_client, home):  # noqa: F811
    client = await hass_ws_client(hass)
    assert (await register(client, device="x.12"))["error"]["message"] == "device"
    assert (await register(client, secret="c2hvcnQ="))["error"]["message"] == "secret"
    assert (await register(client, key="not a key!"))["error"]["message"] == "device"


async def test_the_alarm_tells_it_through_the_relay_and_a_removed_app_is_forgotten(
    hass: HomeAssistant, hass_ws_client, home, aioclient_mock: AiohttpClientMocker  # noqa: F811
):
    client = await hass_ws_client(hass)
    phone = (await register(client))["result"]["id"]
    aioclient_mock.post(f"{RELAY}/v1/send", json={"ok": True})
    assert (await ask(client, "test_notify", notify=[f"paddock_{phone}"]))["success"]
    await hass.async_block_till_done()
    sent = aioclient_mock.mock_calls[-1][2]
    assert sent["device"] == DEVICE and sent["key"] == "k" * 43 and sent["collapse"] == "paddock-alarm"
    assert opened(sent["p"])["t"]
    # nothing readable leaves Home Assistant
    assert "alarm" not in sent["p"].lower()

    # saved as one of the alarm's phones
    assert (await ask(client, "save", settings={"sensors": [ROOM], "notify": [f"paddock_{phone}"]}))["success"]

    aioclient_mock.clear_requests()
    aioclient_mock.post(f"{RELAY}/v1/send", json={"gone": True, "reason": "Unregistered"})
    assert (await ask(client, "test_notify", notify=[f"paddock_{phone}"]))["success"]
    await hass.async_block_till_done()
    assert hass.data["paddock"]["push"].phones == []
