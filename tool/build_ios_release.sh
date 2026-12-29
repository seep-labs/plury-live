#!/usr/bin/env bash
# Builds the iPhone app for release from a folder with a neutral name, because Flutter writes the project's folder into
# the app. Builds the last commit, not uncommitted changes. The result is in build/ios-release/.
#
#   tool/build_ios_release.sh          an unsigned archive, to check the build
#   tool/build_ios_release.sh --sign   also an .ipa for TestFlight, for the publisher's own testers only. The team comes
#                                      from PLURY_LIVE_TEAM or, without that, from DEVELOPMENT_TEAM in
#                                      ios/Flutter/Signing.xcconfig
#   tool/build_ios_release.sh --store  the same, but the .ipa can also be used for the App Store
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD

sign=false
internal=true
case "${1:-}" in
  "") ;;
  --sign) sign=true ;;
  --store) sign=true; internal=false ;;
  *) echo "Usage: $0 [--sign | --store]" >&2; exit 2 ;;
esac

if [ -n "$(git status --porcelain)" ]; then
  echo "Commit or undo your changes first: the app must match a commit." >&2
  exit 1
fi

team=
if $sign; then
  settings=ios/Flutter/Signing.xcconfig
  team=${PLURY_LIVE_TEAM:-}
  if [ -z "$team" ] && [ -f "$settings" ]; then
    team=$(sed -nE 's/^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*([A-Z0-9]+).*/\1/p' "$settings" | tail -1)
  fi
  if [ -z "$team" ]; then
    echo "No team: set PLURY_LIVE_TEAM, or DEVELOPMENT_TEAM in $settings." >&2
    exit 1
  fi
  # An app ID belongs to the first team that registers it, so a personal team must never sign this one.
  if defaults export com.apple.dt.Xcode - 2>/dev/null | TEAM=$team /usr/bin/python3 -I -c '
import os, plistlib, sys
teams = plistlib.loads(sys.stdin.buffer.read()).get("IDEProvisioningTeamByIdentifier", {})
sys.exit(not any(t.get("teamID") == os.environ["TEAM"] and t.get("isFreeProvisioningTeam") for l in teams.values() for t in l))
'; then
    echo "This is a personal team. Use the publisher's team for a release." >&2
    exit 1
  fi
fi

work=$(mktemp -d /private/tmp/plury-live.XXXXXX)
trap 'rm -rf "$work"' EXIT
git archive HEAD | tar x -C "$work"
# The engine's source is large; take the copy that is here. The script below checks it out again as pinned.
for folder in translations pcre2; do
  if [ -d "third_party/$folder" ]; then cp -Rc "third_party/$folder" "$work/third_party/" 2>/dev/null || cp -R "third_party/$folder" "$work/third_party/"; fi
done

# Nothing in the app may tell who built it, or where. The names come from the system, so they are not in this file.
names=(-e /Users/ -e .claude -e "$HOME" -e "$(id -un)")
if [ -n "$(id -F 2>/dev/null)" ]; then names+=(-e "$(id -F)"); fi
check() { # app
  local found
  if found=$(LC_ALL=C /usr/bin/grep -rlaiF "${names[@]}" "$1"); then
    echo "The app names the person or computer that built it, in:" >&2
    echo "$found" >&2
    exit 1
  fi
}

cd "$work"
tool/fetch_engine.sh
flutter pub get --enforce-lockfile
flutter build ipa --release --no-codesign
archive=build/ios/archive/Runner.xcarchive
check "$archive/Products"

out=$root/build/ios-release
rm -rf "$out"
mkdir -p "$out"
cp -R "$archive" "$out/"

if $sign; then
  # Debug symbols stay here: they do name folders of this computer.
  cat > export.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>export</string>
	<key>teamID</key><string>$team</string>
	<key>signingStyle</key><string>automatic</string>
	<key>testFlightInternalTestingOnly</key><$internal/>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>uploadSymbols</key><false/>
</dict>
</plist>
PLIST
  xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist export.plist -exportPath ipa -allowProvisioningUpdates
  mkdir unpacked
  unzip -q ipa/*.ipa -d unpacked
  # Apple's certificate in the signature names its holder. Check this copy without the signature.
  app=$(echo unpacked/Payload/*.app)
  for part in "$app"/Frameworks/*.framework "$app"; do codesign --remove-signature "$part"; done
  find unpacked -name _CodeSignature -prune -exec rm -rf {} +
  rm "$app/embedded.mobileprovision"
  check unpacked
  cp ipa/*.ipa "$out/"
fi
echo "Checked. The result is in build/ios-release/."
