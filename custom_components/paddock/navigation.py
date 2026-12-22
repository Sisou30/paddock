"""The menus chosen on a screen, for every screen of the home: the tablet's bar (`main`) and the phone's tabs
(`phone`: the phone layout of the page and the iPhone app), as many screens as the home wants.

paddock.yaml says them first (`navigation.main`, `navigation.phone`); a screen can change one from the menu itself,
and go back to what paddock.yaml says (null). Kept in `.storage/paddock.navigation`. Only screen ids: what a home does not have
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
# no limit a home would meet (a dozen screens exist): only a bound on what a client may send
MAX = {"main": 30, "phone": 30}


class Invalid(Exception):
    """A list the menu refuses."""


def clean(bar: str, screens: Any) -> list[str] | None:
    """None (back to paddock.yaml), or a list of screen ids, each once. Raises Invalid."""
    if screens is None:
        return None
    if not isinstance(screens, list) or not 1 <= len(screens) <= MAX[bar] or any(not isinstance(s, str) or not SCREEN.match(s) for s in screens):
        raise Invalid(bar)
    return list(dict.fromkeys(screens))


class Navigation:
    def __init__(self, hass: HomeAssistant) -> None:
        self._store: Store[dict[str, Any]] = Store(hass, STORAGE_VERSION, f"{DOMAIN}.navigation")
        self.bars: dict[str, list[str] | None] = {"main": None, "phone": None}
        self._listeners: set[Callable[[dict[str, Any]], None]] = set()

    async def async_start(self) -> None:
        data = await self._store.async_load() or {}
        for bar in MAX:
            try:
                self.bars[bar] = clean(bar, data.get(bar))
            except Invalid:
                self.bars[bar] = None

    def view(self) -> dict[str, Any]:
        return dict(self.bars)

    async def async_save(self, changes: dict[str, Any]) -> None:
        """Only the bars named change; all are checked before any is kept."""
        cleaned = {bar: clean(bar, value) for bar, value in changes.items() if bar in MAX}
        self.bars.update(cleaned)
        self._store.async_delay_save(lambda: dict(self.bars), 1)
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


@websocket_api.websocket_command(
    {vol.Required("type"): "paddock/navigation/save", vol.Optional("main"): vol.Any(list, None), vol.Optional("phone"): vol.Any(list, None)}
)
@websocket_api.async_response
async def ws_save(hass: HomeAssistant, connection: websocket_api.ActiveConnection, msg: dict[str, Any]) -> None:
    try:
        await _nav(hass).async_save({bar: msg[bar] for bar in MAX if bar in msg})
    except Invalid as err:
        connection.send_error(msg["id"], "invalid_navigation", str(err))
        return
    connection.send_result(msg["id"])


@callback
def async_register_navigation_commands(hass: HomeAssistant) -> None:
    for command in (ws_subscribe, ws_save):
        websocket_api.async_register_command(hass, command)
