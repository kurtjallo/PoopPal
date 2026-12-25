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
if plutil -lint -s "$app/PrivacyInfo.xcprivacy" 2>/dev/null; then
	echo "OK       PrivacyInfo.xcprivacy"
else
	echo "MISSING  PrivacyInfo.xcprivacy"
	failed=1
fi
[ $failed = 0 ] && echo "The app is complete." || echo "Do not submit this build."
exit $failed
