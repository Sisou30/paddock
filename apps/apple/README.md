# Paddock — native Apple apps

SwiftUI apps that talk to Home Assistant directly: the iPhone app (with home-screen widgets, one of which also
shows in CarPlay, and a notification extension), an Apple TV app and a Mac app.

**State: work in progress.** These apps were written for one home and are being opened up. They now read the home
from `paddock.yaml`, served by the Paddock integration, like the tablet: lights, shutters, outdoor devices, cameras,
energy, robots. A screen or tab whose block is missing is not shown. Not done yet: Siri and Shortcuts
actions set from the settings, and translations (texts are still French in the code).

App identifier: `how.pad.paddock` (widgets `.widgets`, notifications `.notifications`, Apple TV `.tv`, Mac `.mac`;
shared keychain group `<team>.how.pad.paddock.shared`).

**First launch.** Until there is a home to show, the iPhone app says why and what to do: not signed in yet, Home
Assistant unreachable or refusing the token, the Paddock integration missing, `paddock.yaml` missing, or a
`paddock.yaml` that cannot be read (Home Assistant's message, or where in the file a setting has the wrong shape).
The home last seen on the device is shown while offline.

**Demo.** "Essayer la démo" shows the example home of the repository (`Tests/Fixtures/paddock.example.json`,
bundled with the app) without any server: `Homation/Sources/HA/DemoHome.swift` answers in place of Home Assistant,
and switching things changes them on the device only. Nothing of it reaches the widgets or the keychain. It is for a
first look, App Store screenshots and Apple's review. Launch argument `-demo YES` starts it.

**Talking through a camera.** The live view's microphone uses the `eufy_home_security/talkback/…` commands of the
Anker eufy Home Security integration and shows only when the camera answers that it takes speech. It asks for the
iPhone's microphone at the first press.

## Layout

```
project.yml            XcodeGen project: targets Homation (iPhone), HomationWidgets, HomationNotifications, PaddockTV, PaddockMac
Signing.xcconfig       signing settings; your own team goes in Signing.local.xcconfig (git-ignored)
Shared/                used by every target: sign-in (HALogin), REST calls, keychain, palette, widget actions,
                       the shape of paddock.yaml (PaddockConfig), what the apps make of it (HomeConfig), icons (Symbols)
Homation/Sources/      the iPhone app: HA (WebSocket client), Store (state of the home), Screens, Sheets, Components, App
Widgets/               home-screen widgets (interactive buttons, car, doorbell)
NotificationService/   decrypts a notification of the integration (Shared/PushPhone.swift) and adds the camera picture
Desk/                  Apple TV and Mac apps on a common code (Desk/Common)
scripts/mock_ha.py     a pretend Home Assistant with the example home (`pip install websockets`);
                       MOCK_HOME=none|nofile|invalid|broken|small for the other cases
scripts/sim-shots.sh   screenshots in the simulator, against it
Tests/                 tests of Shared, run on the Mac (scheme SharedTests)
```

## Build

You need a Mac with Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
cd apps/apple
xcodegen
xcodebuild -project Homation.xcodeproj -scheme Homation -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

For a real iPhone: copy `Signing.example.xcconfig` to `Signing.local.xcconfig`, put your Apple Developer team in it,
run `xcodegen` again, open `Homation.xcodeproj` and press Run.

## Security

- The Home Assistant token lives in the keychain (shared group with the widgets and the notification extension),
  readable after the first unlock, never in a backup or on another device. The password is never kept.
- The token is only sent to the addresses of this Home Assistant. Pictures from elsewhere (RAWG, Wikipedia, YouTube,
  Plex through plex-info) are fetched without it.
- What can disarm the house from outside the app (surveillance on/off, "Maison") runs through
  `RunProtectedHomeAction`: iOS asks for Face ID or the code when the iPhone is locked. `RunHomeAction` refuses those
  actions, so Siri and Shortcuts cannot go around it. The gate stays one tap away (CarPlay).
- A camera named by a notification or a `paddock://camera/…` link is opened only when it is one of this home's
  cameras; the notification extension only fetches a picture for a `camera.` entity id.
- Plain `http://` only reaches the home network (App Transport Security); outside, Home Assistant needs `https://`.

Rule 1 of [AGENTS.md](../../AGENTS.md) applies here too: nothing about a real home, and no Apple team or key, in a tracked file.
