# Automations: schedules and modes

The **Automations** tab lets you set the home up to act by itself, from the tablet or the desktop app,
without opening Home Assistant.

- A **mode** is a button that sets several devices at once. *Leaving*: close these shutters, leave those
  ajar, switch the lights off, close the garage door.
- A **schedule** runs by itself. *Pool pump*: on at 06:00, off at 08:00.

Everything is created and changed in the interface: press **+ Mode** or **+ Schedule**, give it a name,
say when it runs, then choose what each device does. A device you do not touch is left alone.

On the Lighting, Shutters and Outdoor pages, the tile of a device driven by an automation carries a badge
(for example *06:00 → 08:00* on the pump). Press it to open the automation; when there are several,
the tab opens on the ones of that device.

## When a schedule runs

| | |
|---|---|
| **Time** | At a set time. With an end time it becomes a range: what was switched on goes off at the end (and the reverse). Shutters and scenes do not move at the end. |
| **Sun** | At sunrise or sunset, or up to an hour before or after. |
| **Presence** | When the last person leaves home, or when the first one comes back. People are those listed under `people` in `paddock.yaml`. |
| **Sensor** | When a sensor turns to *Detected* or to *Nothing*, at once or after staying so for 1, 5, 15 or 30 minutes. *Presence Office: nothing for 5 min*: switch the office off. Only offered when `paddock.yaml` names a sensor: see [Sensors](#sensors). |

Each of them can be limited to some days of the week, and paused with its switch without being deleted.

## Only if… (conditions)

A schedule can carry one or several conditions, checked at the moment it fires.
*At sunset, only if nobody is home*: close the shutters. *When someone comes home, only if it is dark*:
switch the hallway on. *At 22:00, only if the garage door is open*: close it.

| | |
|---|---|
| **Nobody is home** / **Someone is home** | Counted over the people listed under `people` in `paddock.yaml`. With nobody in that file, the condition is not offered. |
| **It is daytime** / **It is dark** | The sun above or below the horizon, at the position of the home in Home Assistant. |
| **Between two times** | From the first to the second; *22:00 → 06:00* goes through midnight. |
| **Device or sensor…** | The list of devices switches to "Only if these devices are…": *On* or *Off* for a light, a device or the heating, *Open* or *Closed* for a shutter, the gate or the garage door. Eight devices at most. **Back to actions** returns the list to what the devices do. |

- **All of them** or **At least one**: from two conditions on, you choose whether all are needed
  (*nobody is home AND it is dark*) or one is enough (*nobody is home OR the living-room shutter is open*).
- A shutter that is ajar or still moving is not "closed". A device that does not answer is neither on nor off:
  its condition is false.
- Only the devices of `paddock.yaml` can be used in a condition, as for actions. The gate can only be closed by
  an automation, but whether it is open can be asked.
- A condition of the same kind as the trigger is not offered: "when everyone has left, if nobody is home" adds
  nothing. A mode (a button) has no condition: somebody pressed it.
- For a time range, conditions are checked when it starts. If the range does not start, nothing happens at its
  end either; once started, it ends even if the conditions have changed in the meantime.
- What cannot be known (a home without a position, for instance) counts as false: when in doubt, an automation
  does nothing.
- A sensor can be a condition too: *Detected* or *Nothing*, in the same list as the devices, eight at most. A sensor that
  does not answer is neither: its condition is false.
- In the list, conditions are written under the moment: *if nobody is home*, *at night, Garage door: open*,
  and with "or" when one is enough.

## Sensors

A schedule can start from a sensor, or have one as a condition. Only the sensors `paddock.yaml` names are offered;
an automation cannot listen to any other:

- the presence detectors already attached to a light (`lighting.lights[].presence`), named *Presence* followed by the name of the light (or of the room when several lights share the detector);
- the "person" sensors of the cameras (`cameras.list[].person`), named *Person* followed by the name of the camera;
- those you add under `automations.sensors`: a door, a window, a motion detector… with, if you like, its two states
  in words (`on: Open`, `off: Closed`).

They are two-state sensors (`binary_sensor`, or an `input_boolean`). A sensor that stops answering and comes back in
the same state starts nothing, and a delay that is running stops as soon as the sensor changes its mind.
Changing an automation resets the delays that are running.

## What devices can do

| Device | Choices |
|---|---|
| Heating (the thermostat of `home.climate`) | Heat, Auto (its own programme), turn off. With *Heat*: one of its presets (Frost, Eco, Comfort, Boost) or a temperature, whichever the thermostat accepts. |
| Lights that can dim | Turn on, brightness, turn off. The brightness is a stepper from 5 % to 100 % in 5 % steps, set in the editor; at the end of a range the light goes off, as with *on*. |
| Other lights, outdoor devices, the amplifier | Turn on, turn off |
| Any light or switch the automation turns on | Under the days, *Turn off after*: never, 1, 5, 15 or 30 min. Those devices go off that many minutes after the automation started. |
| Shutters | Open, ajar (20 %), 50 %, close |
| Scenes | Activate |
| Gate or garage door | Close only |

Only devices already in `paddock.yaml` are offered. An automation can close the gate but never open it:
nothing opens the house on its own. That holds for `home.gate` and for every entry of `home.gates`, and only a gate
whose `command` is a **cover** can be closed: a switch, a script or a button sends one pulse, which would open a
closed gate, so such a gate is not offered (even if the same switch is also listed elsewhere in `paddock.yaml`).

*Office, Wednesdays at 06:30*: Heat, Comfort. With an end time, the heating that was started stops at the end of
the range (and a heating stopped for the range heats again afterwards, with the setting it has). As a condition,
the heating is *On* in any of its modes but off.

## Good to know

- Automations are kept and run by the Paddock integration inside Home Assistant: they work when the tablet
  is off, and every screen (tablet, desktop app) shows the same list.
- They are not Home Assistant automations and do not appear in its *Automations* page. Home Assistant's own
  automations keep working next to them.
- If Home Assistant is stopped at the time a schedule should run, that run is skipped.
- Any signed-in screen can create and change them: see [security.md](security.md).
- They need version 0.4.0 or later of the integration, 0.5.0 for conditions, 0.7.0 for sensors, 0.8.0 for the heating and 0.10.0 for brightness and the turn-off delay (restart Home
  Assistant after updating it). With an older integration, the interface says that the conditions were not kept.
