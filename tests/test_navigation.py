"""The tablet's menu chosen on a screen, kept for every screen of the home."""

from homeassistant.core import HomeAssistant

from .test_automations import paddock  # noqa: F401 - the fixture


async def test_a_screen_changes_the_menu_and_every_screen_sees_it(hass: HomeAssistant, hass_ws_client, paddock):  # noqa: F811
    wall = await hass_ws_client(hass)
    other = await hass_ws_client(hass)
    await other.send_json_auto_id({"type": "paddock/navigation/subscribe"})
    assert (await other.receive_json())["success"]
    assert (await other.receive_json())["event"] == {"main": None, "phone": None}   # paddock.yaml decides

    await wall.send_json_auto_id({"type": "paddock/navigation/save", "main": ["home", "cameras", "home"]})
    assert (await wall.receive_json())["success"]
    assert (await other.receive_json())["event"] == {"main": ["home", "cameras"], "phone": None}

    # the phone's tabs: only they change
    await wall.send_json_auto_id({"type": "paddock/navigation/save", "phone": ["home", "lights"]})
    assert (await wall.receive_json())["success"]
    assert (await other.receive_json())["event"] == {"main": ["home", "cameras"], "phone": ["home", "lights"]}

    # back to paddock.yaml
    await wall.send_json_auto_id({"type": "paddock/navigation/save", "main": None})
    assert (await wall.receive_json())["success"]
    assert (await other.receive_json())["event"] == {"main": None, "phone": ["home", "lights"]}


async def test_only_short_lists_of_screen_ids(hass: HomeAssistant, hass_ws_client, paddock):  # noqa: F811
    client = await hass_ws_client(hass)
    for bad in ([], ["home"] * 0 + ["a" * 30], ["Home!"], [str(i) for i in range(9)], "home"):
        await client.send_json_auto_id({"type": "paddock/navigation/save", "main": bad})
        answer = await client.receive_json()
        assert not answer["success"], bad


async def test_the_phone_has_four_tabs_at_most(hass: HomeAssistant, hass_ws_client, paddock):  # noqa: F811
    client = await hass_ws_client(hass)
    await client.send_json_auto_id({"type": "paddock/navigation/save", "phone": ["home", "lights", "covers", "cameras", "energy"]})
    assert (await client.receive_json())["error"]["message"] == "phone"
