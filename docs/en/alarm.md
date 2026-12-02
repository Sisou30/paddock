# The alarm

The **Automations** tab has an **Alarm** section: one alarm for the home, armed when you leave, that watches
the sensors you chose.

> **For now it is a silent trial.** The alarm goes through all its states, asks for the code and keeps its
> history, but makes no noise and warns no phone. This is the time to see what would have set it off (a cat,
> a camera that is too sensitive) before a siren is wired to it. Sound and notifications come next.

It is not a certified alarm: it depends on Home Assistant and the network, and has no backup battery.

## Settings

The **Settings** button of the section. They can only be changed while the alarm is disarmed.

| Setting | What it does |
|---|---|
| **Sensors that set it off** | Among those `paddock.yaml` names, the same as for automations: `automations.sensors`, the presence detectors of the lights, the "person" sensors of the cameras (see [automations.md](automations.md#sensors)). |
| **Exit delay** | The time to leave home after "Arm": during it, nothing sets the alarm off. From *None* to 10 minutes. |
| **Entry delay** | The time to type the code after a detection, before the alarm goes off. From *None* to 1 minute. |
| **How long it lasts** | Once set off it stays so for that long, then arms itself again. |
| **Arming** | *By itself when everyone has left*: armed when the last person of `people` leaves home. It never disarms by itself. |
| **Code to disarm** | 4 to 8 digits. Without a code, a press is enough to disarm. |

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
- It needs version 0.9.0 or later of the integration (restart Home Assistant after updating it).
