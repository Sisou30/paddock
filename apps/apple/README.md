# Paddock — native Apple apps

SwiftUI apps that talk to Home Assistant directly: the iPhone app (with home-screen widgets, one of which also
shows in CarPlay, and a notification extension), an Apple TV app and a Mac app.

**State: work in progress.** These apps were written for one home and are being opened up. They now read the home
from `paddock.yaml`, served by the Paddock integration, like the tablet: lights, shutters, outdoor devices, cameras,
energy, robots. Not done yet: a first-launch screen for a home without the integration, screens that hide when their
block is missing, widgets set from the settings, and translations (texts are still French in the code).

## Layout

```
project.yml            XcodeGen project: targets Homation (iPhone), HomationWidgets, HomationNotifications, PaddockTV, PaddockMac
Signing.xcconfig       signing settings; your own team goes in Signing.local.xcconfig (git-ignored)
Shared/                used by every target: sign-in (HALogin), REST calls, keychain, palette, widget actions,
                       the shape of paddock.yaml (PaddockConfig), what the apps make of it (HomeConfig), icons (Symbols)
Homation/Sources/      the iPhone app: HA (WebSocket client), Store (state of the home), Screens, Sheets, Components, App
Widgets/               home-screen widgets (interactive buttons, car, doorbell)
NotificationService/   adds the camera picture to a doorbell notification
Desk/                  Apple TV and Mac apps on a common code (Desk/Common)
scripts/mock_ha.py     a pretend Home Assistant with the example home (`pip install websockets`)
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

Rule 1 of [AGENTS.md](../../AGENTS.md) applies here too: nothing about a real home, and no Apple team or key, in a tracked file.
