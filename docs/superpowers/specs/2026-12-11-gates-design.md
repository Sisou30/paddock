# Gates: a portail and a garage door on the home page

Status: draft, not approved. Nothing here is built yet.

## Intent

A home can have one or two openings the family moves often: a gate (portail) and a garage door.
Paddock should show each one on the home page, let someone open it from the wall tablet, and warn when
one stays open too long. Today `home.gate` allows one opening, a garage door, with a `cover` entity.

## Goals

- One or two tiles on the home page, chosen by `paddock.yaml` alone.
- Work with what people really have: a `cover`, or a switch / script / button that opens the door,
  with or without an open/closed sensor.
- An existing `home.gate` keeps working without any change.

## Non-goals

- No sequence logic ("open the gate, then the garage"), no automatic closing.
- No new Home Assistant entities created by Paddock.
- No camera, no sound, no alarm link.

## Anti-goals

- A press must never act without the person pressing: no automation sends a command.
- A tile must never show "open" when Paddock does not know that it is open.

## Configuration (proposal)

```yaml
home:
  gates:
    - name: Garage          # shown on the tile; the tile text is "{name} closed" / "{name} open"
      type: garage          # garage | portail: the icon
      command: switch.garage_door   # cover, switch, script or button
      sensor: binary_sensor.garage_contact   # optional: true = open
      alertAfterMinutes: 10
    - name: Portail
      type: portail
      command: script.open_gate
      sensor: binary_sensor.portail_contact   # optional
      openSeconds: 80       # only without sensor (and not a cover): how long the tile says "open"
      alertAfterMinutes: 2
```

- `home.gate` (legacy): read as one entry of type `garage`, with `entity` as its `command`.
- `command` and `sensor` are different roles; a `cover` gives both itself, so it needs no `sensor`.

## How the state is known (first match wins)

1. `command` is a `cover`: its own state (`open`, `closed`, `opening`, `closing`).
2. A `sensor` is set: `on` means open, `off` means closed. The tile says "moving" only from the cover.
3. Neither: the tile says "open" for `openSeconds` after a press, then "closed". No alert unless
   `openSeconds` is longer than `alertAfterMinutes`.

## How a press acts

- `cover`: open or close, as the cover allows.
- `switch` with `monostable` type: `turn_on` sends one pulse (a remote button). Not `toggle`.
- `script`: `script.turn_on`.
- `button`: `button.press`.

## Home page layout

- One gate: one tile, as today.
- Two gates: two tiles side by side.
- More than two: the first two on the home page; all of them count for the alerts.

## Alerts

- An opening that stays open longer than its `alertAfterMinutes` raises the alert "{name} open".
- Only from states Paddock knows (cover or sensor). A press without a sensor never raises the alert.

## Parts to change (when approved)

- `packages/core/src/config/schema.ts`, `validate.ts` (`home.gates`, legacy `home.gate`).
- `packages/core/src/domain/gate*.ts`: the state rule and the press rule, with tests.
- `apps/tablet/src/stores/gate.store.ts`, `widgets/GateWidget.tsx`, `widgets/AlertsWidget.tsx`,
  `pages/HomePage.tsx` layout.
- `apps/tablet/src/config/paddock.config.example.ts`, `paddock.example.yaml`.
- `docs/en/configuration.md`, `docs/fr/configuration.md`, `docs/*/modules.md` (the setup recipe for
  a script without a cover).
- `apps/apple/Shared/PaddockConfig.swift` and the iPhone home card (today a fixed "Garage" text).
- `tools/discover.ts`: suggest entries whose names contain "portail", "garage", "gate".

## Open questions

- Should `discover` write the `gates` list in the draft, or only list the candidates? (Proposal: write it.)
- The iPhone app follows in the same change (decided by the person who asked for it). It cannot be
  compiled on the machine where this was written: the Swift part must be built and tested on a Mac before
  it is merged, and the pull request must say so.

## Decisions

- Approved 2026-12-11: the shape above, the iPhone app in the same change, `discover` writes the list.
