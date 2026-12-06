#!/bin/zsh
# Build DJIFlow, install it as ~/Applications/DJIFlow.app and run it at login via a LaunchAgent.
# Safe to re-run after editing the code: it rebuilds, re-signs and restarts the agent.
#
#   ./install.sh                         # keep the current target app (or none on first install)
#   DJIFLOW_APP=com.hnc.Discord ./install.sh   # focus this app before dictating ("" = whatever is in front)
#
# Signing: if a keychain identity named "DJIFlow Local Signing" exists (create it once with
# scripts/make-signing-cert.sh), the app is signed with it so macOS keeps the Accessibility
# permission across rebuilds. Otherwise it is ad-hoc signed and you re-grant after every rebuild.
set -e
cd "${0:A:h}"

LABEL=com.madebytle.djiflow
APP="$HOME/Applications/DJIFlow.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/djiflow.log"
CERT_NAME="DJIFlow Local Signing"

# Keep the existing target app unless DJIFLOW_APP is given explicitly.
if [[ -z "${DJIFLOW_APP+x}" && -f "$PLIST" ]]; then
  DJIFLOW_APP=$(/usr/libexec/PlistBuddy -c "Print :EnvironmentVariables:DJIFLOW_APP" "$PLIST" 2>/dev/null || true)
fi
DJIFLOW_APP="${DJIFLOW_APP:-}"

echo "→ building"
mkdir -p build
swiftc -O src/djiflow.swift -o build/djiflow

echo "→ installing $APP"
mkdir -p "$APP/Contents/MacOS"
cp build/djiflow "$APP/Contents/MacOS/djiflow"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>$LABEL</string>
  <key>CFBundleName</key><string>DJIFlow</string>
  <key>CFBundleExecutable</key><string>djiflow</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSUIElement</key><true/>
</dict></plist>
EOF

CERT_SHA1=$(security find-certificate -c "$CERT_NAME" -Z 2>/dev/null | awk '/SHA-1/{print $3; exit}')
if [[ -n "$CERT_SHA1" ]]; then
  echo "→ signing with \"$CERT_NAME\" (permission survives rebuilds)"
  codesign -s "$CERT_SHA1" -f --deep \
    -r="designated => identifier \"$LABEL\" and certificate leaf = H\"$CERT_SHA1\"" "$APP"
else
  echo "→ ad-hoc signing (run scripts/make-signing-cert.sh once to stop re-granting permission)"
  codesign -s - -f --deep "$APP"
fi

echo "→ LaunchAgent (target app: ${DJIFLOW_APP:-<frontmost>})"
mkdir -p "${PLIST:h}" "${LOG:h}"
cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key><array><string>$APP/Contents/MacOS/djiflow</string></array>
  <key>EnvironmentVariables</key><dict><key>DJIFLOW_APP</key><string>$DJIFLOW_APP</string></dict>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ThrottleInterval</key><integer>10</integer>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
</dict></plist>
EOF
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
for i in 1 2 3 4 5; do
  launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null && break
  sleep 1
done

sleep 2
tail -1 "$LOG"
if tail -1 "$LOG" | grep -q "trusted: false"; then
  echo
  echo "⚠️  Turn on DJIFlow in System Settings → Privacy & Security → Accessibility, then run:"
  echo "    launchctl kickstart -k gui/$(id -u)/$LABEL"
  open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
fi
