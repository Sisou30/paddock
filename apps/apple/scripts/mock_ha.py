#!/usr/bin/env python3
"""A pretend Home Assistant for the Apple apps: the example home of the repository, nothing real.

    python3 scripts/mock_ha.py            # ws://127.0.0.1:8765, needs `pip install websockets`

It answers the sign-in, `get_states` (one entity for every id named in the example settings, with a plausible
state), `paddock/config` (Tests/Fixtures/paddock.example.json) and a weather forecast; any service call is
accepted and changes nothing. Two other homes, to see how the apps cope:

    MOCK_HOME=none     Home Assistant without the Paddock integration (paddock/config is refused)
    MOCK_HOME=small    a home with lights and shutters only
    MOCK_HOME=nofile   the integration is there, paddock.yaml is not
    MOCK_HOME=invalid  paddock.yaml cannot be read by Home Assistant (a YAML mistake)
    MOCK_HOME=broken   paddock.yaml is read, but a setting has the wrong shape (the app explains where)
 Launch the app in the simulator with
`-debugToken T -ha.local http://127.0.0.1:8765` (Debug builds only), or use scripts/sim-shots.sh.
"""
import asyncio, json, os, pathlib, re, sys
from datetime import datetime, timedelta, timezone

import websockets

CONFIG = json.loads((pathlib.Path(__file__).parent.parent / "Tests/Fixtures/paddock.example.json").read_text())
HOME = os.environ.get("MOCK_HOME", "")
if HOME == "small":
    CONFIG = {"locale": CONFIG["locale"], "home": {"alerts": {"batteries": [], "batteryLow": 10}}, "covers": CONFIG["covers"],
              "lighting": CONFIG["lighting"], "people": CONFIG["people"], "calendars": [], "sidebar": {"indoor": CONFIG["sidebar"]["indoor"][:1]}}
if HOME == "broken":
    CONFIG = {**CONFIG, "lighting": {**CONFIG["lighting"], "lights": "light.living_room"}}
ENTITY = re.compile(r"^[a-z_]+\.[a-z0-9_]+$")
NOW = datetime.now(timezone.utc)


def ids(value):
    if isinstance(value, dict):
        for v in value.values(): yield from ids(v)
    elif isinstance(value, list):
        for v in value: yield from ids(v)
    elif isinstance(value, str) and ENTITY.match(value) and value.split(".")[0] not in ("media-source",):
        yield value


def state(entity, n):
    domain, name = entity.split(".", 1)
    nice = name.replace("_", " ").capitalize()
    a = {"friendly_name": nice}
    if domain == "light": return ("on" if n % 2 == 0 else "off"), {**a, "brightness": 180, "supported_color_modes": ["brightness"]}
    if domain == "cover": return ("open" if n % 2 else "closed"), {**a, "current_position": 100 if n % 2 else 0}
    if domain == "climate": return "heat", {**a, "temperature": 20.5, "current_temperature": 19.8, "hvac_modes": ["off", "heat", "auto"], "hvac_action": "heating", "min_temp": 7, "max_temp": 30}
    if domain == "weather": return "partlycloudy", {**a, "temperature": 14.2, "humidity": 61, "wind_speed": 12, "temperature_unit": "°C"}
    if domain == "person": return ("home" if n % 2 == 0 else "not_home"), a
    if domain == "vacuum": return "docked", {**a, "battery_level": 92}
    if domain == "media_player": return "idle", {**a, "volume_level": 0.3}
    if domain == "sun": return "above_horizon", {**a, "next_rising": (NOW + timedelta(hours=14)).isoformat(), "next_setting": (NOW + timedelta(hours=4)).isoformat()}
    if domain == "input_text": return "A quiet day: 14° outside, nothing planned tonight.", a
    if domain in ("select", "input_select"): return "normal", {**a, "options": ["normal", "eco", "away"]}
    if domain == "sensor":
        if "humidity" in name: return "48", {**a, "unit_of_measurement": "%"}
        if "battery" in name and "energy" not in name: return "64", {**a, "unit_of_measurement": "%"}
        if "temperature" in name or "setpoint" in name: return str(round(18.5 + (n % 5) * 1.3, 1)), {**a, "unit_of_measurement": "°C"}
        if "energy" in name: return str(round(2.4 + (n % 4) * 1.7, 2)), {**a, "unit_of_measurement": "kWh"}
        if "power" in name: return "640", {**a, "unit_of_measurement": "W"}
        if "rate" in name: return "Blue", a
        return "unknown", a
    return "off", a


STATES = {}
for n, entity in enumerate(sorted(set(ids(CONFIG)))):
    s, attrs = state(entity, n)
    stamp = (NOW - timedelta(minutes=10 + n)).isoformat()
    STATES[entity] = {"entity_id": entity, "state": s, "attributes": attrs, "last_changed": stamp, "last_updated": stamp}


def forecast():
    kinds = ["sunny", "partlycloudy", "cloudy", "rainy", "sunny", "partlycloudy", "rainy"]
    return [{"datetime": (NOW + timedelta(days=d)).isoformat(), "condition": kinds[d % 7], "temperature": 15 + d % 4, "templow": 7 + d % 3, "precipitation": d % 3} for d in range(10)]


NAV = {"main": None, "phone": None}


async def serve(ws):
    await ws.send(json.dumps({"type": "auth_required", "ha_version": "2026.11.0"}))
    await ws.recv()
    await ws.send(json.dumps({"type": "auth_ok", "ha_version": "2026.11.0"}))
    nav_id = None
    async for raw in ws:
        m = json.loads(raw); kind = m.get("type"); i = m["id"]
        async def ok(result=None): await ws.send(json.dumps({"id": i, "type": "result", "success": True, "result": result}))
        async def no(code, message=None): await ws.send(json.dumps({"id": i, "type": "result", "success": False, "error": {"code": code, "message": message or code}}))
        if kind == "get_states": await ok(list(STATES.values()))
        elif kind == "paddock/config" and HOME == "none": await no("unknown_command", "Unknown command.")
        elif kind == "paddock/config" and HOME == "nofile": await no("not_found", "paddock.yaml is missing next to configuration.yaml")
        elif kind == "paddock/config" and HOME == "invalid":
            await no("invalid_config", "while parsing a block mapping\n  in \"/config/paddock.yaml\", line 12, column 3\nexpected <block end>, but found '-'\n  in \"/config/paddock.yaml\", line 14, column 3")
        elif kind == "paddock/config": await ok(CONFIG)
        elif kind == "paddock/navigation/subscribe":
            nav_id = i; await ok(); await ws.send(json.dumps({"id": i, "type": "event", "event": NAV}))
        elif kind == "paddock/navigation/save":
            NAV.update({k: m[k] for k in ("main", "phone") if k in m}); await ok(); await ws.send(json.dumps({"id": nav_id, "type": "event", "event": NAV}))
        elif kind == "call_service" and m.get("domain") == "weather":
            await ok({"context": {}, "response": {m["target"]["entity_id"]: {"forecast": forecast()}}})
        elif kind == "call_service" and m.get("domain") == "calendar":
            await ok({"context": {}, "response": {m["target"]["entity_id"]: {"events": []}}})
        elif kind == "call_service":
            print("call", m.get("domain"), m.get("service"), json.dumps(m.get("service_data", {})), flush=True); await ok({"context": {}})
        elif kind and kind.startswith(("paddock/automations", "camera/", "media_source/", "media_player/")): await no("unknown_command")
        else: await ok()


async def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    async with websockets.serve(serve, "127.0.0.1", port):
        print(f"pretend Home Assistant on ws://127.0.0.1:{port} ({len(STATES)} entities)", flush=True)
        await asyncio.Future()


asyncio.run(main())
