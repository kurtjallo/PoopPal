#!/bin/bash
# Checks a finished archive before you submit it. Run: docs/launch/check-app.sh "<archive>"
set -u
app=$(ls -d "${1:?Give the path of the .xcarchive}"/Products/Applications/*.app 2>/dev/null | head -1)
[ -n "$app" ] || { echo "No app found in $1"; exit 1; }

failed=0
for key in SupabaseURL SupabasePublishableKey InviteDomain CFBundleIcons.CFBundlePrimaryIcon.CFBundleIconName CFBundleShortVersionString; do
	value=$(plutil -extract "$key" raw "$app/Info.plist" 2>/dev/null) || value=""
	if [ -n "${value//[[:space:]]/}" ]; then
		echo "OK       $key: $value"
	else
		echo "MISSING  $key"
		failed=1
	fi
done
# The log and the login go to this address.
if [[ $(plutil -extract SupabaseURL raw "$app/Info.plist" 2>/dev/null) != https://* ]]; then
	echo "WRONG    SupabaseURL must start with https://"
	failed=1
fi
# The server sends no email without the check for robots. Only the keys that Cloudflare gives for tests do not start with 0x.
if [ "$(plutil -extract EmailSignIn raw "$app/Info.plist" 2>/dev/null)" = YES ] &&
	[[ $(plutil -extract TurnstileSiteKey raw "$app/Info.plist" 2>/dev/null) != 0x* ]]; then
	echo "MISSING  TurnstileSiteKey of a real widget. Email sign-in is on, and it cannot work without the check for robots"
	failed=1
fi
# An older Xcode leaves out the age check, and without the permission Apple never answers it.
sdk=$(plutil -extract DTPlatformVersion raw "$app/Info.plist" 2>/dev/null)
if [ "$(printf '%s\n' 26.2 "${sdk:-0}" | sort -V | head -1)" != 26.2 ]; then
	echo "WRONG    Build with Xcode 26.2 or later. This one used iOS ${sdk:-unknown}"
	failed=1
fi
if ! codesign -d --entitlements - "$app" 2>/dev/null | grep -q com.apple.developer.declared-age-range; then
	echo "MISSING  The Declared Age Range permission"
	failed=1
fi
if plutil -lint -s "$app/PrivacyInfo.xcprivacy" 2>/dev/null; then
	echo "OK       PrivacyInfo.xcprivacy"
else
	echo "MISSING  PrivacyInfo.xcprivacy"
	failed=1
fi
[ $failed = 0 ] && echo "The app is complete." || echo "Do not submit this build."
exit $failed
