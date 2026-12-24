# Two Homes, iPhone — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The iPhone app switches between two homes, shows the dot and the other doorbell, and gets both homes' notifications.

**Architecture:** The keys in use today stay the main home; the second has its own. `HomeStore` shows one `HomeSlot` at a time; a second `HAClient` watches the other. One encryption key per home tells which one a notification comes from.

**Tech Stack:** Swift, SwiftUI, XCTest (`SharedTests`), XcodeGen. No new dependency.

**Spec:** `docs/superpowers/specs/2026-12-24-deux-maisons-design.md`. **Needs** Task 1 of the tablet plan.

## Global Constraints

- Update in place must not sign anyone out: `ha.token`, `ha.local`, `ha.external`, `paddock.config`, `push.secret`, `push.phone` keep their meaning (main home).
- Widgets and quick actions read the main home only. Mac and Apple TV unchanged, and they must still build.
- The main home's `multiHome` defines the pair; the second home's block is ignored. Hidden in the demo.
- Tokens stay in the Keychain. The relay and `custom_components/paddock` do not change.
- Each task ends with `xcodegen`, the `Homation` build and the `SharedTests` scheme passing, then a commit.

## Review Focus

1. Updating with an existing sign-in: still signed in, widgets still work (Task 1).
2. Switching while an answer of the previous home is on its way: it must not land in the new one (Task 2).
3. Same camera entity id in both homes: the notification's picture comes from the right one (Task 4).
4. Second home forgotten: its notifications no longer open, its token is gone (Task 4).
5. Second home unreachable: a way back to the main one is always on screen (Task 2).

---

### Task 1: The two slots

**Files:** Create `apps/apple/Shared/HomeSlot.swift`, `apps/apple/Tests/HomeSlotTests.swift`.

**Produces:**
```swift
enum HomeSlot: String, CaseIterable { case main, second
    var tokenKey: String; var configKey: String; var secretKey: String   // Keychain
    var localKey: String; var externalKey: String; var phoneKey: String  // UserDefaults
}
```
- [ ] Failing test: `.main` gives exactly `ha.token`, `paddock.config`, `push.secret`, `ha.local`, `ha.external`, `push.phone`; `.second` gives six other, distinct names. Implement → PASS. Commit.

### Task 2: Sign in to the second home and switch

**Files:** Modify `Homation/Sources/Store/HomeStore.swift`, `Sources/App/RootView.swift` (`Header`), `Sources/App/FirstRun.swift`, `Sources/Sheets/Sheets.swift` (settings), `Shared/HomeConfig.swift`.

**Produces:** `HomeStore.slot: HomeSlot` (kept in `UserDefaults["home.slot"]`), `HomeStore.homes: (names: [String], otherURL: String)?` (from the main configuration), `HomeStore.switchHome(to: HomeSlot)`, `HomeStore.forgetSecondHome()`.

- [ ] `switchHome`: stop the client, raise a generation number that every pending load checks, empty entities, automations, alarm, pictures; apply that slot's cached configuration; connect. Only `.main` writes `Keychain.haURLs` and reloads widgets.
- [ ] Header: on the home tab the title is `name ›`; touched, the two buttons take its place (5 s, outside tap). Other tabs: `name · date` on the small line. Without `multiHome`: today's header.
- [ ] First switch: the existing sign-in, address prefilled, saved in `.second`. Cancel and "unreachable" both offer the way back. Settings: forget the second home.
- [ ] Verify in the simulator with two `Tests/mock_ha.py` on two ports (give the second its own `multiHome`-less config): switch both ways, stop one, update over a signed-in build. Commit.

### Task 3: The dot

**Files:** Create `Shared/HomeDot.swift`, `Tests/HomeDotTests.swift`, `Homation/Sources/Store/HomeStore+OtherHome.swift`; modify `RootView.swift`.

**Produces:** `enum HomeDot { case alarm, unreachable, event, none; static func of(connected: Bool, alarm: Bool, alerts: Int, unseen: Bool) -> HomeDot }`; `HomeStore.otherDot: HomeDot`.

- [ ] Failing tests with the same four cases as `homes.test.ts` of the tablet plan. Implement → PASS.
- [ ] A second `HAClient` watches the other slot while the app is in front, stopped in the background. Alerts counted: openings with nobody home (`OpeningRules`), person sensors, gate left open. Not signed in: grey.
- [ ] Verify each colour in the simulator. Commit.

### Task 4: Notifications of both homes

**Files:** Modify `Shared/PushPhone.swift`, `NotificationService/NotificationService.swift`, `Sources/Store/HomeStore+Push.swift`, `Sources/App/Push.swift`; test `Tests/PushPhoneTests.swift`.

**Produces:** `PushPhone.secret(for: HomeSlot) -> String`, `PushPhone.open(_ blob: String, secrets: [HomeSlot: String]) -> (slot: HomeSlot, message: [String: Any])?`; `userInfo["home"] = slot.rawValue`.

- [ ] Failing test: a blob sealed with the second key (AES-GCM, `combined`, base64) opens as `.second`; with neither key → nil. Implement → PASS.
- [ ] `registerPhone` sends the current slot's secret and keeps its phone id; the watching client registers too, so the second home knows this phone as soon as it is signed in.
- [ ] Extension: picture from the slot's token and address (store the second's address in the shared Keychain); title prefixed with the home name. Tapping switches, then opens the camera.
- [ ] `forgetSecondHome` erases token, secret, address and configuration.
- [ ] Verify on a real iPhone with the test instances and a relay build. Commit.

### Task 5: The other home's doorbell

**Files:** Modify `HomeStore+OtherHome.swift`, `HomeStore+Cameras.swift`, `Sources/Screens/CameraLive.swift`.

- [ ] App open and the other home rings (same 120 s rule as today's `doorbellChanged`): full screen live view fed by the watching client, the home name written large, its actions sent to that home. A ring at the shown home wins.
- [ ] Ring or person there marks `unseen`, cleared on switching.
- [ ] Verify with the mock servers. Commit.

### Task 6: Guides

**Files:** `docs/{en,fr}/notifications.md`, `apps/apple/README.md`, `apps/apple/PARITY.md`.

- [ ] Both homes notify (turned on in each home's settings); widgets and quick actions stay on the main one; Mac and Apple TV not yet. `pnpm check:private` → PASS. Commit.
