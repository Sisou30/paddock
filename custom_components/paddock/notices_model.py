"""The notifications of the home, besides the alarm: what can be told, to which phones, in which words.

Pure functions (no Home Assistant), tested on their own. The running part is notices.py.
  doorbell  someone rang (cameras.doorbell.event), with the camera's picture
  person    a camera saw someone (the "person" sensor of a camera, or home.alerts.people)
  gate      the gate is still open after home.gate.alertAfterMinutes
  battery   a battery of home.alerts.batteries went under home.alerts.batteryLow
"""

from __future__ import annotations

from typing import Any

from .alarm_model import notify_targets
from .automations_model import Invalid

KINDS = ("doorbell", "person", "gate", "battery")
DEFAULTS: dict[str, Any] = {"phones": [], "kinds": list(KINDS)}
# a camera that keeps seeing someone tells the phones once in this time
PERSON_QUIET_S = 600
# a child pressing the doorbell again and again: one notification
DOORBELL_QUIET_S = 30

MESSAGES: dict[str, dict[str, tuple[str, str]]] = {
    "fr": {
        "doorbell": ("Sonnette", "Quelqu'un sonne à la porte."),
        "person": ("{where}", "Personne détectée"),
        "gate": ("Toujours ouvert", "{gate} : ouvert depuis {n} min."),
        "battery": ("Pile faible", "{name} : {n} %"),
        "test": ("Paddock", "Les notifications de la maison arriveront sur ce téléphone."),
    },
    "en": {
        "doorbell": ("Doorbell", "Someone is at the door."),
        "person": ("{where}", "Person detected"),
        "gate": ("Still open", "{gate}: open for {n} min."),
        "battery": ("Low battery", "{name}: {n} %"),
        "test": ("Paddock", "The home's notifications will arrive on this phone."),
    },
    "es": {
        "doorbell": ("Timbre", "Alguien llama a la puerta."),
        "person": ("{where}", "Persona detectada"),
        "gate": ("Sigue abierto", "{gate}: abierto desde hace {n} min."),
        "battery": ("Batería baja", "{name}: {n} %"),
        "test": ("Paddock", "Las notificaciones de la casa llegarán a este teléfono."),
    },
    "de": {
        "doorbell": ("Türklingel", "Jemand steht vor der Tür."),
        "person": ("{where}", "Person erkannt"),
        "gate": ("Noch offen", "{gate}: seit {n} Min. offen."),
        "battery": ("Batterie schwach", "{name}: {n} %"),
        "test": ("Paddock", "Die Benachrichtigungen des Hauses kommen auf dieses Telefon."),
    },
    "it": {
        "doorbell": ("Campanello", "Qualcuno suona alla porta."),
        "person": ("{where}", "Persona rilevata"),
        "gate": ("Ancora aperto", "{gate}: aperto da {n} min."),
        "battery": ("Batteria scarica", "{name}: {n} %"),
        "test": ("Paddock", "Le notifiche della casa arriveranno su questo telefono."),
    },
    "pl": {
        "doorbell": ("Dzwonek", "Ktoś dzwoni do drzwi."),
        "person": ("{where}", "Wykryto osobę"),
        "gate": ("Wciąż otwarte", "{gate}: otwarte od {n} min."),
        "battery": ("Słaba bateria", "{name}: {n} %"),
        "test": ("Paddock", "Powiadomienia z domu będą przychodzić na ten telefon."),
    },
    "ru": {
        "doorbell": ("Звонок", "Кто-то звонит в дверь."),
        "person": ("{where}", "Обнаружен человек"),
        "gate": ("Всё ещё открыто", "{gate}: открыто {n} мин."),
        "battery": ("Батарея разряжена", "{name}: {n} %"),
        "test": ("Paddock", "Уведомления дома будут приходить на этот телефон."),
    },
    "zh": {
        "doorbell": ("门铃", "有人在门口按门铃。"),
        "person": ("{where}", "检测到人"),
        "gate": ("仍然开着", "{gate}：已开 {n} 分钟。"),
        "battery": ("电量低", "{name}：{n}%"),
        "test": ("Paddock", "家里的通知会发送到这部手机。"),
    },
    "sv": {
        "doorbell": ("Dörrklocka", "Någon ringer på dörren."),
        "person": ("{where}", "Person upptäckt"),
        "gate": ("Fortfarande öppen", "{gate}: öppen i {n} min."),
        "battery": ("Lågt batteri", "{name}: {n} %"),
        "test": ("Paddock", "Hemmets aviseringar kommer till den här telefonen."),
    },
    "ja": {
        "doorbell": ("ドアベル", "誰かがドアベルを鳴らしています。"),
        "person": ("{where}", "人を検知しました"),
        "gate": ("開いたままです", "{gate}：{n} 分間開いています。"),
        "battery": ("電池残量低下", "{name}：{n}%"),
        "test": ("Paddock", "家の通知はこの電話に届きます。"),
    },
}


def _block(value: Any) -> dict[str, Any]:
    return value if isinstance(value, dict) else {}


def _entity(value: Any, domain: str) -> str | None:
    return value if isinstance(value, str) and value.startswith(domain + ".") else None


def camera_name(config: dict[str, Any] | None, camera: str | None) -> str:
    for cam in _block((config or {}).get("cameras")).get("list") or []:
        if isinstance(cam, dict) and cam.get("entity") == camera:
            return str(cam.get("name") or camera)
    return camera or ""


def doorbell(config: dict[str, Any] | None) -> tuple[str, str | None] | None:
    """The doorbell's event entity, and its camera."""
    bell = _block(_block((config or {}).get("cameras")).get("doorbell"))
    event = _entity(bell.get("event"), "event")
    return (event, _entity(bell.get("camera"), "camera")) if event else None


def person_sensors(config: dict[str, Any] | None) -> list[tuple[str, str, str | None]]:
    """(sensor, name, camera) of what sees people: home.alerts.people, else the cameras' person sensors."""
    config = config or {}
    listed = _block(_block(config.get("home")).get("alerts")).get("people")
    out: list[tuple[str, str, str | None]] = []
    if isinstance(listed, list) and listed:
        for p in listed:
            if isinstance(p, dict) and (sensor := _entity(p.get("sensor"), "binary_sensor")):
                out.append((sensor, str(p.get("name") or sensor), None))
        return out
    for cam in _block(config.get("cameras")).get("list") or []:
        if isinstance(cam, dict) and (sensor := _entity(cam.get("person"), "binary_sensor")):
            out.append((sensor, str(cam.get("name") or sensor), _entity(cam.get("entity"), "camera")))
    return out


def gate(config: dict[str, Any] | None) -> tuple[str, str, int] | None:
    """The gate, its name and after how many minutes open it is worth telling."""
    g = _block(_block((config or {}).get("home")).get("gate"))
    entity = _entity(g.get("entity"), "cover")
    if not entity:
        return None
    after = g.get("alertAfterMinutes")
    return entity, str(g.get("name") or entity), after if isinstance(after, int) and not isinstance(after, bool) and after > 0 else 10


def batteries(config: dict[str, Any] | None) -> tuple[list[str], float]:
    alerts = _block(_block((config or {}).get("home")).get("alerts"))
    low = alerts.get("batteryLow")
    listed = [b for b in alerts.get("batteries") or [] if _entity(b, "sensor")]
    return listed, float(low) if isinstance(low, (int, float)) and not isinstance(low, bool) else 10.0


def available(config: dict[str, Any] | None) -> list[str]:
    """What this home can tell, from paddock.yaml."""
    has = {
        "doorbell": doorbell(config) is not None,
        "person": bool(person_sensors(config)),
        "gate": gate(config) is not None,
        "battery": bool(batteries(config)[0]),
    }
    return [k for k in KINDS if has[k]]


def clean(settings: Any) -> dict[str, Any]:
    """Settings from a screen, checked. Raises Invalid."""
    if not isinstance(settings, dict):
        raise Invalid("settings")
    kinds = settings.get("kinds", DEFAULTS["kinds"])
    if not isinstance(kinds, list) or any(k not in KINDS for k in kinds):
        raise Invalid("kinds")
    return {"phones": notify_targets(settings.get("phones", [])), "kinds": [k for k in KINDS if k in kinds]}


def notice(kind: str, locale: Any, camera: str | None = None, **fields: Any) -> dict[str, Any]:
    """The `notify.mobile_app_…` call (and what a Paddock iPhone gets) for one notification."""
    texts = MESSAGES.get(str(locale or "").split("-")[0].lower(), MESSAGES["en"])
    title, message = texts[kind]
    tag = f"paddock-{kind}"
    data: dict[str, Any] = {
        "tag": tag,
        "group": tag,
        # someone at the door gets through a Focus; the rest waits for a look
        "push": {"interruption-level": "time-sensitive" if kind == "doorbell" else "active"},
        "ttl": 0,
        "priority": "high",
        "channel": "Paddock",
    }
    if camera:
        data["camera"] = camera   # the Paddock app: the picture, and the live view on a tap
        data["entity_id"] = camera   # the Home Assistant app: the same
    return {"title": title.format(**fields), "message": message.format(**fields), "data": data}
