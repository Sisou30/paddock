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
| Rate of the day | `packages/core/src/domain/rate.ts` | `Homation/Sources/Screens/RateCard.swift` |

The phone keeps every field it receives when it saves something back (an automation, the alarm settings):
a field it does not show must not be lost.

## Screens

| Tablet (phone layout) | iPhone |
|---|---|
| Home: alerts, summary, weather, indoor and pool, thermostat or heating rooms, gate, quick actions, agenda | Accueil |
| Lights, Covers, Cleaning, Outdoor, Automations (with the alarm) | Maison › Éclairage, Volets, Ménage, Extérieur, Auto |
| Cameras | Caméras |
| Cinema, Gaming, Music | Loisirs › Cinéma, Jeux, Musique |
| Energy, Heating | Énergie › Énergie, Chauffage |

## Known gaps

- Languages: the iPhone app is in French only (the tablet follows `locale`).
- Widgets and Siri actions: a fixed list, not built from `paddock.yaml` yet.
- The alarm's full-screen alert with the keypad is only shown while the app is open; closed, the phone gets a
  notification through the relay (docs/en/notifications.md).
- Mini player on Home.
