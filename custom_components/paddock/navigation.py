"""The tablet's menu chosen on a screen: which screens are always in the bar, for every screen of the home.

paddock.yaml says it first (`navigation.main`); a screen can change it from the menu itself, and go back to what
paddock.yaml says (`main` null). Kept in `.storage/paddock.navigation`. Only screen ids: what a home does not have
is left out by the screens themselves.
"""

from __future__ import annotations

from collections.abc import Callable
import re
from typing import Any

import voluptuous as vol

from homeassistant.components import websocket_api
from homeassistant.core import HomeAssistant, callback
from homeassistant.helpers.storage import Store

from .const import DOMAIN

STORAGE_VERSION = 1
SCREEN = re.compile(r"^[a-z]{2,20}$")
MAX_MAIN = 7


class Invalid(Exception):
    """A list the menu refuses."""


def clean(main: Any) -> list[str] | None:
    """None (back to paddock.yaml), or a short list of screen ids, each once. Raises Invalid."""
    if main is None:
        return None
    if not isinstance(main, list) or not 1 <= len(main) <= MAX_MAIN or any(not isinstance(s, str) or not SCREEN.match(s) for s in main):
        raise Invalid("main")
    return list(dict.fromkeys(main))


class Navigation:
    def __init__(self, hass: HomeAssistant) -> None:
        self._store: Store[dict[str, Any]] = Store(hass, STORAGE_VERSION, f"{DOMAIN}.navigation")
        self.main: list[str] | None = None
        self._listeners: set[Callable[[dict[str, Any]], None]] = set()

    async def async_start(self) -> None:
        data = await self._store.async_load() or {}
        try:
            self.main = clean(data.get("main"))
        except Invalid:
            self.main = None

    def view(self) -> dict[str, Any]:
        return {"main": self.main}

    async def async_save(self, main: Any) -> None:
        self.main = clean(main)
        self._store.async_delay_save(lambda: {"main": self.main}, 1)
        for listener in list(self._listeners):
            listener(self.view())

    @callback
    def async_listen(self, listener: Callable[[dict[str, Any]], None]) -> Callable[[], None]:
        self._listeners.add(listener)
        return lambda: self._listeners.discard(listener)


def _nav(hass: HomeAssistant) -> Navigation:
    return hass.data[DOMAIN]["navigation"]


@websocket_api.websocket_command({vol.Required("type"): "paddock/navigation/subscribe"})
@callback
def ws_subscribe(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    """The menu now, then again each time a screen changes it."""

    @callback
    def forward(view: dict[str, Any]) -> None:
        connection.send_message(websocket_api.event_message(msg["id"], view))

    connection.subscriptions[msg["id"]] = _nav(hass).async_listen(forward)
    connection.send_result(msg["id"])
    forward(_nav(hass).view())


@websocket_api.websocket_command({vol.Required("type"): "paddock/navigation/save", vol.Required("main"): vol.Any(list, None)})
@websocket_api.async_response
async def ws_save(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _nav(hass).async_save(msg["main"])
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_navigation", str(err))
        return
    connection.send_result(msg["id"])


@callback
def async_register_navigation_commands(hass: HomeAssistant) -> None:
    for command in (ws_subscribe, ws_save):
        websocket_api.async_register_command(hass, command)
