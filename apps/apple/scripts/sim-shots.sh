#!/bin/zsh
# Build + captures de chaque écran dans le simulateur, contre le faux Home Assistant de la maison d'exemple : lancer d'abord `python3 scripts/mock_ha.py` (port 8765).
# usage : scripts/sim-shots.sh [dossier_sortie] [thème dark|light] [écrans…]
#   écran = id[:section][:bottom|middle]  ex. home  covers  music:bottom  music:middle  cameras  cameras:events  live:camera.front_door  plus
#   (ids : home lights covers heating cinema gaming music energy outdoor cleaning cameras automations ; plus = la feuille Plus ouverte)
set -e
DIR="${0:A:h}/.."
OUT="${1:-/tmp/paddock-shots}"
THEME="${2:-dark}"
shift 2 2>/dev/null || true
SCREENS=("$@")
[ ${#SCREENS[@]} -eq 0 ] && SCREENS=(home home::bottom lights covers outdoor cameras cameras:events cinema music energy plus)
SIM="${SIM:-iPhone 17 Pro}"
mkdir -p "$OUT"
cd "$DIR"
xcodegen generate -q >/dev/null
xcodebuild -project Homation.xcodeproj -scheme Homation -destination "platform=iOS Simulator,name=$SIM" \
  -derivedDataPath /tmp/paddock-shots-dd build -quiet 2>&1 | grep -E "error:|warning: .*Homation/Sources" || true
APP=/tmp/paddock-shots-dd/Build/Products/Debug-iphonesimulator/Homation.app
xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 2>/dev/null || true
xcrun simctl install "$SIM" "$APP"
for s in "${SCREENS[@]}"; do
  IFS=: read -r tab sec pos <<< "$s"
  args=(-debugToken T -ha.local http://127.0.0.1:8765 -theme $THEME -scrollBottom $([ "$pos" = bottom ] && echo YES || echo NO) -scrollMiddle $([ "$pos" = middle ] && echo YES || echo NO) -live "" -forgetHome ${FORGET:-NO})
  case $tab in
    cameras) args+=(-screen cameras -camTab ${sec:-live}) ;;
    live) args+=(-screen cameras -live $sec) ;;
    plus) args+=(-screen home -plus YES) ;;
    *) args+=(-screen $tab) ;;
  esac
  xcrun simctl terminate "$SIM" how.pad.paddock 2>/dev/null || true
  xcrun simctl launch "$SIM" how.pad.paddock "${args[@]}" >/dev/null
  sleep 5
  xcrun simctl io "$SIM" screenshot "$OUT/${s//:/_}.png" >/dev/null 2>&1
done
echo "OK $OUT"
