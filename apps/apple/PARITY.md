# Parity with the tablet

The iPhone app shows what the tablet's phone layout shows (`apps/tablet/src/phone`), from the same `paddock.yaml`
and the same Paddock integration. A feature added to the tablet is added here too, or listed below as a gap.

When a shape changes in `packages/core` (and in `custom_components/paddock/*_model.py`), change its Swift mirror in
the same pull request:

| Shape | TypeScript | Swift |
|---|---|---|
| `paddock.yaml` | `packages/core/src/config/schema.ts` | `Shared/PaddockConfig.swift` |
| Automations | `packages/core/src/domain/automations.ts` | `Homation/Sources/Store/Automations.swift` |
| Alarm | `packages/core/src/domain/alarm.ts` | `Homation/Sources/Store/Alarm.swift` |
| Heating rooms | `packages/core/src/domain/heating.ts` | `Homation/Sources/Screens/HeatingScreen.swift` (`Heating`) |
| Heating machine, room temperatures | `packages/core/src/domain/machine.ts` | `Shared/HeatingRules.swift` (iPhone, Apple TV and Mac); the Home tile’s lines and the fault alert: iPhone |
| Doors and windows | `packages/core/src/domain/openings.ts` | `Shared/OpeningRules.swift`, `Homation/Sources/Screens/Openings.swift` |
| Rate of the day | `packages/core/src/domain/rate.ts` | `Homation/Sources/Screens/RateCard.swift` |
| The phone's tabs | `packages/core/src/domain/navigation.ts` (`bar: 'phone'`) | `Homation/Sources/App/Navigation.swift` (`PhoneBar`) |

The phone keeps every field it receives when it saves something back (an automation, the alarm settings):
a field it does not show must not be lost.

## Screens

| Tablet (phone layout) | iPhone |
|---|---|
| Every screen: four tabs (`navigation.phone`), the others behind More, Edit in More | The same: four tabs, the others behind Plus, Modifier in Plus |
| Turned sideways, the whole page becomes the tablet layout | The app stays upright; only the live camera (picture full screen, buttons over it) and a recorded event (picture or video full screen) turn. `AppDelegate.orientations` and `UISupportedInterfaceOrientations` in `project.yml` |
| No microphone on the live view yet | Talking through a camera or a doorbell: `Shared/Talk.swift`, `TalkSession`, `TalkButton` (the eufy integration's `talkback/…` commands) |
| Turned sideways, the whole page becomes the tablet layout | The app stays upright; only the live camera turns (picture full screen, buttons over it). `AppDelegate.orientations` and `UISupportedInterfaceOrientations` in `project.yml` |
| Gate tiles: opening on foot, padlock, resting buttons (`home.gates`) | The same rules (`HomeStore`, `GateCard`); the Mac and Apple TV apps have none of them |
| No zoom on a camera's picture | Pinch to zoom the live view and a recorded event, double tap to reset (`Zoomable`, `Shared/Zoom.swift`) |
| No notification of its own | A tap on a detection's notification opens its recorded event (video, else picture), with a button to the live view; the doorbell opens the live view (`NotifiedEventView`, `Shared/EventMatch.swift`) |

## Known gaps

- Liquid Glass: a look of the iPhone and iPad app only (theme menu, iOS 26 and later, `LiquidGlass.swift`); off by
  default on the iPhone, on by default on the iPad.
- iPad: the same app. From 700 points wide a side bar replaces the tabs and the pages take two or three columns
  (`Wide.swift`); a narrower window is the phone's layout.
- Languages: the iPhone app is in French only (the tablet follows `locale`).
- Button widgets: built from `paddock.yaml` ("Edit widget"). Siri and Shortcuts actions: still a fixed list.
- The alarm's full-screen alert with the keypad is only shown while the app is open; closed, the phone gets a
  notification through the relay (docs/en/notifications.md).
- Mini player on Home.
- Cleaning: a robot without a `modes` grid shows its kinds, fan speeds, readings and alerts on the iPhone, as on the
  tablet; the Mac and Apple TV apps do not yet.
- Cleaning with several robots: the iPhone shows two, the second driven simply (no kinds, fan speeds or readings); the
  tablet shows them all in full.
