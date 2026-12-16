# The alarm

The **Automations** tab has an **Alarm** section: one alarm for the home, armed when you leave, that watches
the sensors you chose.

> **For now it is a silent trial.** The alarm goes through all its states, asks for the code, keeps its history
> and can [tell your phones](#telling-the-phones), but makes no noise. This is the time to see what would have
> set it off (a cat, a camera that is too sensitive) before a siren is wired to it.

It is not a certified alarm: it depends on Home Assistant and the network, and has no backup battery.

## Settings

The **Settings** button of the section. They can only be changed while the alarm is disarmed.

| Setting | What it does |
|---|---|
| **Sensors that set it off** | Among those `paddock.yaml` names, the same as for automations: `automations.sensors`, the presence detectors of the lights, the "person" sensors of the cameras (see [automations.md](automations.md#sensors)). |
| **Exit delay** | The time to leave home after "Arm": during it, nothing sets the alarm off. From *None* to 10 minutes. |
| **Entry delay** | The time to type the code after a detection, before the alarm goes off. From *None* to 1 minute. |
| **How long it lasts** | Once set off it stays so for that long, then arms itself again. |
| **Arming** | *By itself when everyone has left the zone*: armed when the last person of `people` leaves the chosen zone. It never disarms by itself. See [The zone](#the-zone). |
| **Code to disarm** | 4 to 8 digits. Without a code, a press is enough to disarm. |


## Telling the phones

In the settings, **Tell these phones** lists the **iPhones of the Paddock app** (once it is connected to the home and
allowed to notify) and the phones where the **Home Assistant app** is installed (its `notify.mobile_app_…`
services). Those ticked get a notification:

- on a **detection** (the sensor, and the time left before the alarm);
- when the alarm **goes off**;
- when it **arms by itself**, or could not (someone cannot be located).

The first two are urgent: on an iPhone they get through a Focus. A new alert replaces the last one, and disarming
takes it off the phones. During the silent trial the title starts with "Trial". **Send a test** checks that a phone
gets them, before saving. The messages are in the language of `paddock.yaml` (`locale`).

Only these phones can be chosen: the alarm cannot call any other service. It needs version 0.12.0 of the
integration, and 0.13.0 for iPhones of the Paddock app.

iPhones of the Paddock app are told through the Paddock relay (`push.pad.how`, its code is in
[`server/push-relay`](../../server/push-relay)), which alone holds Apple's key. Each iPhone makes its own key and
gives it to its Home Assistant only: every notification is encrypted for it before it leaves, and neither the relay
nor Apple can read it. They only see the title "Paddock". An alert is not taken back from these iPhones on
disarming: the next one replaces it.

## The home's other notifications

Next to **Settings**, the **Notifications** button (a bell on the iPhone) sets what Home Assistant tells the same
phones besides the alarm, even when the apps are closed. Only what `paddock.yaml` names is offered:

| Notification | When | What allows it |
|---|---|---|
| **Someone rings** | at each ring, with the camera's picture | `cameras.doorbell` |
| **A camera sees someone** | at most once every 10 minutes per camera | a camera's `person` sensor, or `home.alerts.people` |
| **Gate left open** | once, when it has been open for `alertAfterMinutes` | `home.gate` |
| **Low battery** | once, when it goes under `batteryLow` | `home.alerts.batteries` |

With no phone chosen, nothing is sent. A doorbell rung again within 30 seconds tells once. If the home runs wild
(an automation in a loop, a sensor that flickers), each phone gets at most 30 notifications an hour; the alarm's
always get through. It needs version 0.13.0 of the integration.

## The zone

With automatic arming, you choose a **zone of Home Assistant**, the one drawn on its map (**Settings → Zones**;
*Home* always exists). While a person of `people` is in the zone, the alarm does not arm by itself; when the last
one leaves it, it arms. A zone wider than the house (the street, 300 to 500 m) keeps it from arming while someone
is in the garden or at the neighbours'.

How Paddock knows who is in the zone:

- **A phone that gives its position** (the Home Assistant app): its distance to the centre of the zone. The GPS
  accuracy counts towards "in the zone": better to arm a little late than with someone at home.
- **A tracker without a position** (router, Wi-Fi): the zone Home Assistant names. *Home* counts as inside a wider
  zone around it; *away* counts as out.
- **Someone without a tracker** ("unknown" in Home Assistant): Paddock cannot tell where they are. By default the
  alarm then does **not** arm by itself, since that person may be at home, and the history says so ("Not armed:
  someone not located"). The option **Ignore people who cannot be located** counts only those who can be.

The settings show live who is in the zone, out, or not located, and what would happen at the next departure.

## Day to day

1. **Arm**: the countdown of the exit delay is shown ("Armed in 0:42"), then "Armed".
2. **A sensor detects something**: every screen leaves its screensaver and shows which sensor it was, the time
   left and the keypad. The right code disarms.
3. **Nobody types the code**: the alarm is "Set off" for the time chosen, then arms itself again.

It can also be disarmed at any time from the section ("Disarm", or "Cancel" during the exit delay).
After five wrong codes in a row, the keypad refuses everything for a minute.

The **history**, in the settings, keeps the last forty lines: armed, detection and by which sensor, set off,
disarmed, wrong code.

## Good to know

- The alarm is kept and run by the Paddock integration inside Home Assistant: it works when the tablet is off,
  stays armed through a restart of Home Assistant, and every screen shows the same state.
- Only a hash of the code is kept, never the code; no screen can read it.
- A sensor that stops answering and comes back has detected nothing. A sensor already detecting when the alarm
  arms does not set it off: it takes a new detection.
- At each change of state the integration fires the event `paddock_alarm` (`state`, `before`, `sensor`,
  `silent`). A Home Assistant automation can use it, for instance to send a notification.
- It follows the `automations.enabled` setting: without automations, no alarm.
- It needs version 0.9.0 or later of the integration, 0.11.0 for the zone (restart Home Assistant after updating it).
