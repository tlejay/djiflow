#!/bin/zsh
# Stop DJIFlow and remove the app + LaunchAgent. The link button goes back to being "volume up".
LABEL=com.madebytle.djiflow
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Applications/DJIFlow.app"
tccutil reset Accessibility "$LABEL" >/dev/null 2>&1 || true
echo "DJIFlow removed. (Signing identity \"DJIFlow Local Signing\" stays in your login keychain; delete it in Keychain Access if you like.)"
