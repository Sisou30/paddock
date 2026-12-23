"""The alarm: its rules, with nothing from Home Assistant in here (so they can be tested alone).

One alarm for the home, set up from the Paddock interface and kept by the integration:

    {
      "sensors": ["binary_sensor.living_room_person", "binary_sensor.front_door"],
      "exit": 60, "entry": 30, "duration": 3, "auto_arm": false, "zone": "zone.home",
      "ignore_untracked": false, "silent": true,
    }

Settings
  sensors   the sensors of paddock.yaml that set it off once armed (the same list as for automations)
  exit      seconds between "arm" and armed: the time to leave
  entry     seconds between a detection and the alarm: the time to type the code
  duration  minutes it stays set off; then it is armed again, ready for the next detection
  auto_arm  armed by itself when the last person of paddock.yaml has left `zone`
  auto_disarm
            only with auto_arm, and only for an alarm that armed by itself: disarmed when the first person of
            paddock.yaml comes into `zone`. Stricter than arming: a position counts as inside only when the
            whole circle of its GPS accuracy is inside (`whereabouts(strict=True)`), so that one imprecise fix
            far from home cannot disarm the house. A wide zone, advised for arming, would disarm from the street:
            choose a small one (the house and its garden) when this is on. Told in the history and on the phones.
  zone      a zone of Home Assistant, drawn on its map (zone.home by default): inside it nobody arms the alarm
  ignore_untracked
            false (the default): a person Home Assistant cannot place (no tracker, "unknown") may be inside, so
            the alarm does not arm by itself. true: only the people it can place count.
  silent    a trial: it goes through its states and writes its history, and makes no noise
  notify    phones of the Home Assistant app (their `notify.mobile_app_…` services) told when it detects something,
            goes off, arms by itself or could not; during a trial too, said so in the message
A code (4 to 8 digits) can be asked to disarm it. Only its salted hash is kept, never the code.

States
  disarmed → arming (exit delay) → armed → pending (entry delay) → triggered → armed again after `duration`
  Disarming leads back to "disarmed" from any of them.

The same shapes are described for the interface in packages/core/src/domain/alarm.ts: change both.
"""

from __future__ import annotations

from datetime import datetime, timedelta
import hashlib
import hmac
import math
import re
import secrets
from typing import Any

from .automations_model import ENTITY_ID, Invalid

STATES = ("disarmed", "arming", "armed", "pending", "triggered")
MAX_SENSORS = 24
MAX_EXIT = 900
MAX_ENTRY = 300
MAX_DURATION = 30
DEFAULTS: dict[str, Any] = {
    "sensors": [],
    "exit": 60,
    "entry": 30,
    "duration": 3,
    "auto_arm": False,
    "auto_disarm": False,
    "zone": "zone.home",
    "ignore_untracked": False,
    "silent": True,
    "notify": [],
}
ZONE = re.compile(r"^zone\.[a-z0-9_]+$")
# only the phones of the Home Assistant app: an alarm cannot be made to call any other service
# a phone of the Home Assistant app (`notify.mobile_app_…`), or one of the Paddock app (push.py)
NOTIFIER = re.compile(r"^(mobile_app_[a-z0-9_]{1,80}|paddock_[0-9a-f]{12})$")
MAX_NOTIFY = 8

CODE = re.compile(r"^\d{4,8}$")
HASH_ROUNDS = 120_000
# wrong codes in a row before the keypad is refused for a while
MAX_TRIES = 5
LOCK_SECONDS = 60
LOG_KEPT = 40


def _whole(value: Any, low: int, high: int, code: str) -> int:
    if not isinstance(value, int) or isinstance(value, bool) or not low <= value <= high:
        raise Invalid(code)
    return value


def _zone(value: Any) -> str:
    if not isinstance(value, str) or not ZONE.match(value):
        raise Invalid("zone")
    return value


def clean(value: Any, sensors: set[str]) -> dict[str, Any]:
    """The settings as kept, or Invalid with the name of what is wrong. Only sensors paddock.yaml names."""
    if not isinstance(value, dict):
        raise Invalid("settings")
    chosen = value.get("sensors", [])
    if not isinstance(chosen, list) or len(chosen) > MAX_SENSORS:
        raise Invalid("sensors")
    kept: list[str] = []
    for entity in chosen:
        if not isinstance(entity, str) or not ENTITY_ID.match(entity) or entity not in sensors:
            raise Invalid("sensor")
        if entity not in kept:
            kept.append(entity)
    return {
        "sensors": kept,
        "exit": _whole(value.get("exit", DEFAULTS["exit"]), 0, MAX_EXIT, "exit"),
        "entry": _whole(value.get("entry", DEFAULTS["entry"]), 0, MAX_ENTRY, "entry"),
        "duration": _whole(value.get("duration", DEFAULTS["duration"]), 1, MAX_DURATION, "duration"),
        "auto_arm": value.get("auto_arm") is True,
        # it only works through the presence listener that auto_arm sets up
        "auto_disarm": value.get("auto_arm") is True and value.get("auto_disarm") is True,
        "zone": _zone(value.get("zone", DEFAULTS["zone"])),
        "ignore_untracked": value.get("ignore_untracked") is True,
        # anything but an explicit false keeps the trial on: noise is asked for, never assumed
        "silent": value.get("silent") is not False,
        "notify": _notify(value.get("notify", [])),
    }


def _notify(value: Any) -> list[str]:
    if not isinstance(value, list) or len(value) > MAX_NOTIFY or any(not isinstance(n, str) or not NOTIFIER.match(n) for n in value):
        raise Invalid("notify")
    return list(dict.fromkeys(value))


def notify_targets(value: Any) -> list[str]:
    """Phones named by a screen (a test message): the same check as the settings. Raises Invalid."""
    return _notify(value)


def notifier_name(service: str) -> str:
    """What the Home Assistant app named the phone: mobile_app_pixel_de_sam → Pixel de sam."""
    words = service.removeprefix("mobile_app_").replace("_", " ").strip()
    return words[:1].upper() + words[1:]


# ---------- what the phones are told, in the language of paddock.yaml ----------

MESSAGES: dict[str, dict[str, tuple[str, str]]] = {
    "fr": {
        "pending": ("Alarme : détection", "{sensor}. Elle se déclenche dans {n} s si personne ne la désarme."),
        "triggered": ("Alarme déclenchée", "{sensor}."),
        "auto": ("Alarme armée", "Tout le monde est parti : elle s'est armée toute seule."),
        "auto_open": ("Alarme armée · ouverture", "Tout le monde est parti : elle s'est armée toute seule. Resté ouvert : {sensor}."),
        "auto_disarm": ("Alarme désarmée", "{sensor} est rentré·e : elle s'est désarmée toute seule."),
        "auto_blocked": ("Alarme pas armée", "Tout le monde semble parti, mais quelqu'un n'est pas localisé."),
        "test": ("Paddock", "Les alertes de l'alarme arriveront sur ce téléphone."),
        "trial": ("Essai", "Essai silencieux : rien ne sonne."),
    },
    "en": {
        "pending": ("Alarm: detection", "{sensor}. It goes off in {n} s unless someone disarms it."),
        "triggered": ("Alarm went off", "{sensor}."),
        "auto": ("Alarm armed", "Everyone has left: it armed by itself."),
        "auto_open": ("Alarm armed · left open", "Everyone has left: it armed by itself. Left open: {sensor}."),
        "auto_disarm": ("Alarm disarmed", "{sensor} came home: it disarmed by itself."),
        "auto_blocked": ("Alarm not armed", "Everyone seems to have left, but someone cannot be located."),
        "test": ("Paddock", "The alarm's alerts will arrive on this phone."),
        "trial": ("Trial", "Silent trial: nothing rings."),
    },
    "es": {
        "pending": ("Alarma: detección", "{sensor}. Se dispara en {n} s si nadie la desarma."),
        "triggered": ("Alarma disparada", "{sensor}."),
        "auto": ("Alarma armada", "Todos se han ido: se ha armado sola."),
        "auto_open": ("Alarma armada · abierto", "Todos se han ido: se ha armado sola. Sigue abierto: {sensor}."),
        "auto_disarm": ("Alarma desarmada", "{sensor} ha llegado a casa: se ha desarmado sola."),
        "auto_blocked": ("Alarma no armada", "Todos parecen haberse ido, pero alguien no está localizado."),
        "test": ("Paddock", "Las alertas de la alarma llegarán a este teléfono."),
        "trial": ("Prueba", "Prueba silenciosa: nada suena."),
    },
    "de": {
        "pending": ("Alarm: Erkennung", "{sensor}. Er löst in {n} s aus, wenn niemand ihn entschärft."),
        "triggered": ("Alarm ausgelöst", "{sensor}."),
        "auto": ("Alarm scharf", "Alle sind weg: Er hat sich selbst scharf geschaltet."),
        "auto_open": ("Alarm scharf · offen", "Alle sind weg: Er hat sich selbst scharf geschaltet. Noch offen: {sensor}."),
        "auto_disarm": ("Alarm unscharf", "{sensor} ist nach Hause gekommen: Er hat sich selbst unscharf geschaltet."),
        "auto_blocked": ("Alarm nicht scharf", "Alle scheinen weg zu sein, aber jemand ist nicht geortet."),
        "test": ("Paddock", "Die Meldungen des Alarms kommen auf dieses Telefon."),
        "trial": ("Probe", "Stille Probe: Nichts klingelt."),
    },
    "it": {
        "pending": ("Allarme: rilevamento", "{sensor}. Scatta tra {n} s se nessuno lo disinserisce."),
        "triggered": ("Allarme scattato", "{sensor}."),
        "auto": ("Allarme inserito", "Sono usciti tutti: si è inserito da solo."),
        "auto_open": ("Allarme inserito · aperto", "Sono usciti tutti: si è inserito da solo. Rimasto aperto: {sensor}."),
        "auto_disarm": ("Allarme disinserito", "{sensor} è tornato a casa: si è disinserito da solo."),
        "auto_blocked": ("Allarme non inserito", "Sembrano usciti tutti, ma qualcuno non è localizzato."),
        "test": ("Paddock", "Gli avvisi dell'allarme arriveranno su questo telefono."),
        "trial": ("Prova", "Prova silenziosa: non suona nulla."),
    },
    "pl": {
        "pending": ("Alarm: wykrycie", "{sensor}. Włączy się za {n} s, jeśli nikt go nie rozbroi."),
        "triggered": ("Alarm włączony", "{sensor}."),
        "auto": ("Alarm uzbrojony", "Wszyscy wyszli: uzbroił się sam."),
        "auto_open": ("Alarm uzbrojony · otwarte", "Wszyscy wyszli: uzbroił się sam. Zostało otwarte: {sensor}."),
        "auto_disarm": ("Alarm rozbrojony", "{sensor} wrócił do domu: rozbroił się sam."),
        "auto_blocked": ("Alarm nieuzbrojony", "Wszyscy chyba wyszli, ale ktoś nie jest zlokalizowany."),
        "test": ("Paddock", "Powiadomienia alarmu będą przychodzić na ten telefon."),
        "trial": ("Próba", "Cicha próba: nic nie dzwoni."),
    },
    "ru": {
        "pending": ("Сигнализация: обнаружение", "{sensor}. Сработает через {n} с, если её не снять с охраны."),
        "triggered": ("Сигнализация сработала", "{sensor}."),
        "auto": ("Сигнализация на охране", "Все ушли: она встала на охрану сама."),
        "auto_open": ("На охране · открыто", "Все ушли: сигнализация встала на охрану сама. Открыто: {sensor}."),
        "auto_disarm": ("Сигнализация снята", "{sensor} вернулся домой: она снялась с охраны сама."),
        "auto_blocked": ("Сигнализация не на охране", "Похоже, все ушли, но кто-то не определён."),
        "test": ("Paddock", "Оповещения сигнализации будут приходить на этот телефон."),
        "trial": ("Проба", "Тихая проба: ничего не звенит."),
    },
    "zh": {
        "pending": ("警报：检测到动静", "{sensor}。如无人解除，{n} 秒后触发。"),
        "triggered": ("警报已触发", "{sensor}。"),
        "auto": ("警报已布防", "所有人都已离开：已自动布防。"),
        "auto_open": ("警报已布防 · 有未关闭", "所有人都已离开：已自动布防。未关闭：{sensor}。"),
        "auto_disarm": ("警报已撤防", "{sensor} 已回家：已自动撤防。"),
        "auto_blocked": ("警报未布防", "所有人似乎都已离开，但有人无法定位。"),
        "test": ("Paddock", "警报通知将发送到这部手机。"),
        "trial": ("试运行", "静默试运行：不会响铃。"),
    },
    "sv": {
        "pending": ("Larm: upptäckt", "{sensor}. Det går igång om {n} s om ingen avlarmar det."),
        "triggered": ("Larmet har gått", "{sensor}."),
        "auto": ("Larmet är på", "Alla har gått: det larmade på sig självt."),
        "auto_open": ("Larmet är på · öppet", "Alla har gått: det larmade på sig självt. Står öppet: {sensor}."),
        "auto_disarm": ("Larmet är av", "{sensor} har kommit hem: det larmade av sig självt."),
        "auto_blocked": ("Larmet inte på", "Alla verkar ha gått, men någon kan inte lokaliseras."),
        "test": ("Paddock", "Larmets aviseringar kommer till den här telefonen."),
        "trial": ("Test", "Tyst test: inget ringer."),
    },
    "ja": {
        "pending": ("アラーム：検知", "{sensor}。解除されなければ {n} 秒後に作動します。"),
        "triggered": ("アラーム作動", "{sensor}。"),
        "auto": ("アラーム警戒中", "全員が外出しました。自動で警戒を開始しました。"),
        "auto_open": ("アラーム警戒中 · 開いています", "全員が外出しました。自動で警戒を開始しました。開いたまま：{sensor}。"),
        "auto_disarm": ("アラーム解除", "{sensor} が帰宅しました。自動で解除しました。"),
        "auto_blocked": ("アラーム未警戒", "全員外出したようですが、位置が不明な人がいます。"),
        "test": ("Paddock", "アラームの通知はこの電話に届きます。"),
        "trial": ("試運転", "サイレント試運転：音は鳴りません。"),
    },
}

TAG = "paddock-alarm"


# the device classes of a contact on something that opens
OPENING_CLASSES = ("door", "window", "garage_door", "opening")


def left_open(sensors: dict[str, str], classes: dict[str, str]) -> list[str]:
    """Among the sensors watched (entity → "on" / "off"), the doors and windows that are open.

    They do not set the alarm off, which only reacts to a change: the people who left are told.
    """
    return [entity for entity, state in sensors.items() if state == "on" and classes.get(entity) in OPENING_CLASSES]


def notification(what: str, locale: Any, sensor: str = "", seconds: int = 0, silent: bool = False) -> dict[str, Any]:
    """The `notify.mobile_app_…` call for an event: pending, triggered, auto, auto_open, auto_disarm, auto_blocked, test.

    One tag for all: a new alert replaces the last one on the phone, and disarming clears it (`clear`).
    What asks for someone now (a detection, the alarm) is time-sensitive: it gets through a Focus on an iPhone.
    """
    texts = MESSAGES.get(str(locale or "").split("-")[0].lower(), MESSAGES["en"])
    title, message = texts[what]
    message = message.format(sensor=sensor or "—", n=seconds)
    if silent and what in ("pending", "triggered"):
        title = f"{texts['trial'][0]} · {title}"
        message = f"{message} {texts['trial'][1]}"
    urgent = what in ("pending", "triggered")
    return {
        "title": title,
        "message": message,
        "data": {
            "tag": TAG,
            "group": TAG,
            # iPhone: through a Focus when it matters
            "push": {"interruption-level": "time-sensitive" if urgent else "active"},
            # Android: at once, on its own channel
            "ttl": 0,
            "priority": "high",
            "channel": "Paddock",
        },
    }


def clear() -> dict[str, Any]:
    """Takes the alert off the phones (disarmed)."""
    return {"message": "clear_notification", "data": {"tag": TAG}}


# ---------- where people are, with respect to the zone ----------

UNPLACED = ("unknown", "unavailable", "")


def _distance_m(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    rad = math.radians
    a = math.sin(rad(lat2 - lat1) / 2) ** 2 + math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.sin(rad(lon2 - lon1) / 2) ** 2
    return 2 * 6_371_000 * math.asin(math.sqrt(a))


def _number(value: Any) -> float | None:
    return float(value) if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def _circle(zone: dict[str, Any] | None) -> tuple[float, float, float] | None:
    attrs = (zone or {}).get("attributes") or {}
    lat, lon, radius = _number(attrs.get("latitude")), _number(attrs.get("longitude")), _number(attrs.get("radius"))
    return (lat, lon, radius) if lat is not None and lon is not None and radius is not None else None


def whereabouts(person: dict[str, Any] | None, zone: dict[str, Any] | None, zones: list[dict[str, Any]], strict: bool = False) -> str:
    """Where a person is with respect to the chosen zone: "inside", "outside" or "unknown".

    `person` and the zones are states as plain data: {"entity_id", "state", "attributes"}.
    With a position (a phone's GPS), its distance to the centre decides, its accuracy counting towards inside:
    an alarm armed by mistake with someone at home is worse than one armed a little late.
    Without one, its state does: a zone it is in counts as inside when that zone is the chosen one or lies
    within it (Home Assistant names the smallest zone a person is in, so "home" inside a wider zone is inside).
    "not_home" is outside. No tracker, "unknown", "unavailable": unknown.

    `strict` is for disarming, where doubt must count the other way: a position is inside only when its whole
    circle of accuracy is (`distance + accuracy <= radius`), so a poor fix far from home never disarms the house.
    """
    if person is None or person.get("state") in UNPLACED:
        return "unknown"
    circle = _circle(zone)
    if circle is None:
        # the zone was deleted or has no position: nobody can be said to have left it
        return "unknown"
    lat, lon, radius = circle
    attrs = person.get("attributes") or {}
    plat, plon = _number(attrs.get("latitude")), _number(attrs.get("longitude"))
    if plat is not None and plon is not None:
        accuracy = _number(attrs.get("gps_accuracy")) or 0.0
        if strict:
            return "inside" if _distance_m(lat, lon, plat, plon) + accuracy <= radius else "outside"
        accuracy = min(accuracy, radius)
        return "inside" if _distance_m(lat, lon, plat, plon) - accuracy <= radius else "outside"
    state = person["state"]
    if state == "not_home":
        return "outside"
    named = next(
        (
            z
            for z in zones
            if (state == "home" and z.get("entity_id") == "zone.home")
            or str((z.get("attributes") or {}).get("friendly_name", "")).casefold() == state.casefold()
        ),
        None,
    )
    if named is None:
        return "outside"
    if named.get("entity_id") == (zone or {}).get("entity_id"):
        return "inside"
    small = _circle(named)
    return "inside" if small is not None and _distance_m(lat, lon, small[0], small[1]) <= radius else "outside"


def may_arm(places: list[str], ignore_untracked: bool) -> str | None:
    """Can the alarm arm by itself now? None when it can; else why not: "inside", "unknown" or "nobody"."""
    if "inside" in places:
        return "inside"
    if "unknown" in places and not ignore_untracked:
        return "unknown"
    if "outside" not in places:
        # nobody can be placed: nobody can be said to have left
        return "nobody"
    return None


# ---------- the code ----------


def valid_code(code: Any) -> bool:
    return isinstance(code, str) and bool(CODE.match(code))


def hash_code(code: str, salt: str | None = None) -> dict[str, str]:
    """What is kept of a code. Slow on purpose: run it outside the event loop."""
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac("sha256", code.encode(), bytes.fromhex(salt), HASH_ROUNDS)
    return {"salt": salt, "hash": digest.hex()}


def check_code(code: Any, kept: dict[str, str] | None) -> bool:
    """Is this the code? Without a code kept, anything passes. Slow on purpose, like hash_code."""
    if not kept:
        return True
    if not isinstance(code, str) or not code:
        return False
    return hmac.compare_digest(hash_code(code, kept["salt"])["hash"], kept["hash"])


def locked_until(tries: int, last_wrong: datetime | None) -> datetime | None:
    """Until when the keypad refuses everything, after too many wrong codes in a row."""
    if tries < MAX_TRIES or last_wrong is None:
        return None
    return last_wrong + timedelta(seconds=LOCK_SECONDS)


# ---------- the states ----------


def _state(name: str, now: datetime, until: datetime | None = None, sensor: str | None = None) -> dict[str, Any]:
    out: dict[str, Any] = {"state": name, "since": now.isoformat()}
    if until is not None:
        out["until"] = until.isoformat()
    if sensor is not None:
        out["sensor"] = sensor
    return out


def disarmed(now: datetime) -> dict[str, Any]:
    return _state("disarmed", now)


def arrival_disarms(state: dict[str, Any], by_itself: bool, was_inside: bool, is_inside: bool) -> bool:
    """The first person of paddock.yaml comes into the zone while the alarm armed itself: it disarms.

    Only an alarm that armed by itself: one armed by hand still asks for the code. A triggered one too.
    """
    return by_itself and not was_inside and is_inside and state["state"] in ("arming", "armed", "pending")


def arm(settings: dict[str, Any], now: datetime) -> dict[str, Any]:
    """Armed at once without an exit delay, else after it."""
    if settings["exit"] <= 0:
        return _state("armed", now)
    return _state("arming", now, now + timedelta(seconds=settings["exit"]))


def detect(state: dict[str, Any], settings: dict[str, Any], entity: str, now: datetime) -> dict[str, Any] | None:
    """A sensor has just detected something: the new state, or None when it changes nothing.

    Only once armed, and only a sensor of the settings. During the exit delay people are still leaving;
    during the entry delay or the alarm, a second sensor adds nothing.
    """
    if state["state"] != "armed" or entity not in settings["sensors"]:
        return None
    if settings["entry"] <= 0:
        return _state("triggered", now, now + timedelta(minutes=settings["duration"]), entity)
    return _state("pending", now, now + timedelta(seconds=settings["entry"]), entity)


def advance(state: dict[str, Any], settings: dict[str, Any], now: datetime) -> list[dict[str, Any]]:
    """The states gone through since `state`, as time passed (none when nothing is due yet).

    Several at once after Home Assistant was stopped for a while: an entry delay that ran out while it
    was down has set the alarm off, and that alarm may be over too.
    """
    steps: list[dict[str, Any]] = []
    current = state
    while "until" in current:
        due = datetime.fromisoformat(current["until"])
        if due > now:
            break
        if current["state"] == "arming":
            current = _state("armed", due)
        elif current["state"] == "pending":
            current = _state("triggered", due, due + timedelta(minutes=settings["duration"]), current.get("sensor"))
        elif current["state"] == "triggered":
            current = _state("armed", due)
        else:
            break
        steps.append(current)
    return steps


def logged(log: list[dict[str, Any]], what: str, at: datetime, sensor: str | None = None) -> list[dict[str, Any]]:
    """The history with one more line, the oldest dropped.

    `what`: a state, or ended, wrong_code, auto (armed by itself), auto_disarm (disarmed by itself: `sensor` is the
    person who came home), auto_blocked (everyone placed has left the zone,
    but someone could not be placed, so it did not arm).
    """
    entry: dict[str, Any] = {"at": at.isoformat(), "what": what}
    if sensor is not None:
        entry["sensor"] = sensor
    return [*log, entry][-LOG_KEPT:]
