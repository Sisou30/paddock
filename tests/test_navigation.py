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
    for bad in ([], ["home"] * 0 + ["a" * 30], ["Home!"], ["home"] * 31, "home"):
        await client.send_json_auto_id({"type": "paddock/navigation/save", "main": bad})
        answer = await client.receive_json()
        assert not answer["success"], bad


async def test_as_many_tabs_as_the_home_wants(hass: HomeAssistant, hass_ws_client, paddock):  # noqa: F811
    client = await hass_ws_client(hass)
    every = ["home", "lights", "covers", "heating", "cinema", "gaming", "music", "energy", "outdoor", "cleaning", "cameras", "automations"]
    for bar in ("main", "phone"):
        await client.send_json_auto_id({"type": "paddock/navigation/save", bar: every})
        assert (await client.receive_json())["success"], bar
    await client.send_json_auto_id({"type": "paddock/navigation/subscribe"})
    assert (await client.receive_json())["success"]
    assert (await client.receive_json())["event"] == {"main": every, "phone": every}
