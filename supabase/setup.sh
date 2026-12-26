#!/bin/bash
# Sets up the real Supabase project: settings, database, secrets, and functions.
# It asks before each change, never shows a secret, and can run again at any time.
# See supabase/README.md.
set -euo pipefail
cd "$(dirname "$0")/.."
export NPM_CONFIG_UPDATE_NOTIFIER=false

values=supabase/.env.setup
names="PROJECT_REF"
apple="APPLE_TEAM_ID APPLE_SIGN_IN_KEY_ID APPLE_SIGN_IN_KEY_FILE APNS_KEY_ID APNS_KEY_FILE"
optional="GOOGLE_CLIENT_ID GOOGLE_WEB_CLIENT_ID SMTP_HOST SMTP_PORT SMTP_USER SMTP_SENDER SMTP_PASSWORD_FILE TURNSTILE_SITE_KEY TURNSTILE_SECRET_FILE"
app_settings=Config/Local.xcconfig

supabase() { npx --yes supabase@3.8.0 "$@"; }
stop() { echo >&2; printf '%s\n' "$@" >&2; exit 1; }
ask() {
	local answer=""
	printf '\n%s [y/N] ' "$1"
	read -r answer || true
	case "$answer" in y | Y | yes) return 0 ;; *) echo "Skipped."; return 1 ;; esac
}
# Reads JSON from the CLI. `d` is the answer, and `ref` is the project.
json() { node -e '
	const d = JSON.parse(require("fs").readFileSync(0, "utf8")), ref = process.argv[2];
	const value = eval(process.argv[1]);
	if (value) console.log(value);' "$1" "${PROJECT_REF:-}"; }

# 1. Tools

for tool in npx node openssl curl; do
	command -v "$tool" >/dev/null || stop "$tool is missing. Install Node.js 20 or later from https://nodejs.org, which includes npx."
done

# 2. Values

if [ ! -f "$values" ]; then
	(
		umask 077
		cat >"$values" <<-'TEMPLATE'
			# Git ignores this file. It holds no secret, only where to find the files with the keys and the password.
			# The 20 letters in the address of your project in the Supabase dashboard
			PROJECT_REF=

			# The iPhone app needs all five. Leave them empty if you only use the web app, because they need a paid Apple account.
			# Apple Developer portal > Membership
			APPLE_TEAM_ID=
			# The key for Sign in with Apple, and the path of its .p8 file
			APPLE_SIGN_IN_KEY_ID=
			APPLE_SIGN_IN_KEY_FILE=
			# The key for notifications (APNs), and the path of its .p8 file
			APNS_KEY_ID=
			APNS_KEY_FILE=

			# Optional: Google. Without this, nobody can sign in with Google.
			# The ID of the Google client for iOS. It ends with .apps.googleusercontent.com
			GOOGLE_CLIENT_ID=
			# The ID of the Google client for the web app. It ends the same way
			GOOGLE_WEB_CLIENT_ID=

			# Optional: email and password. Without all seven, nobody can sign in with an email.
			# Your email service shows these. The sender is the address that people see.
			SMTP_HOST=
			SMTP_PORT=
			SMTP_USER=
			SMTP_SENDER=
			# The path of a file that holds only the password
			SMTP_PASSWORD_FILE=
			# The check for robots. Cloudflare dashboard > Turnstile > your widget shows both keys.
			TURNSTILE_SITE_KEY=
			# The path of a file that holds only the secret key
			TURNSTILE_SECRET_FILE=
		TEMPLATE
	)
	stop "Fill in $values, and then run this script again. Nothing was changed."
fi

# Reads the file as text, so nothing in it can run.
for name in $names $apple $optional; do
	value=$(sed -n "s/^[[:space:]]*$name=//p" "$values" | tail -1 | tr -d '\r' | sed -e 's/[[:space:]]*$//' -e 's/^"\(.*\)"$/\1/')
	case "$value" in "~/"*) value="$HOME/${value#"~/"}" ;; esac
	printf -v "$name" '%s' "$value"
done

problems=()
check() { # name, pattern, what it looks like
	if [ -z "${!1}" ]; then problems+=("- $1 is empty"); elif ! [[ ${!1} =~ $2 ]]; then problems+=("- $1 must be $3"); fi
}
check_key() { # name of the file, name of the key ID
	if [ -z "${!1}" ]; then
		problems+=("- $1 is empty")
	elif [ ! -f "${!1}" ]; then
		problems+=("- $1 points to a file that does not exist")
	elif ! grep -q 'BEGIN PRIVATE KEY' "${!1}" || ! openssl pkey -in "${!1}" -noout 2>/dev/null; then
		problems+=("- $1 is not a .p8 key from Apple")
	elif [[ ${!1##*/} =~ ^AuthKey_([A-Z0-9]{10})\.p8$ && ${BASH_REMATCH[1]} != "${!2}" ]]; then # the name that Apple gives it
		problems+=("- $1 is the key ${BASH_REMATCH[1]}, but $2 is ${!2:-empty}")
	fi
}
check_secret() { # name of the file
	if [ -z "${!1}" ]; then
		problems+=("- $1 is empty")
	elif [ ! -f "${!1}" ]; then
		problems+=("- $1 points to a file that does not exist")
	elif [ -z "$(tr -d '[:space:]' <"${!1}")" ]; then
		problems+=("- $1 points to an empty file")
	fi
}
check PROJECT_REF '^[a-z]{20}$' '20 small letters'
if [ -n "$APPLE_TEAM_ID$APPLE_SIGN_IN_KEY_ID$APPLE_SIGN_IN_KEY_FILE$APNS_KEY_ID$APNS_KEY_FILE" ]; then
	check APPLE_TEAM_ID '^[A-Z0-9]{10}$' '10 capital letters and digits'
	check APPLE_SIGN_IN_KEY_ID '^[A-Z0-9]{10}$' '10 capital letters and digits'
	check_key APPLE_SIGN_IN_KEY_FILE APPLE_SIGN_IN_KEY_ID
	check APNS_KEY_ID '^[A-Z0-9]{10}$' '10 capital letters and digits'
	check_key APNS_KEY_FILE APNS_KEY_ID
fi

for name in GOOGLE_CLIENT_ID GOOGLE_WEB_CLIENT_ID; do
	if [ -n "${!name}" ]; then check "$name" '^[A-Za-z0-9-]+\.apps\.googleusercontent\.com$' 'the ID of a Google client'; fi
done
TURNSTILE_SECRET=""
if [ -n "$SMTP_HOST$SMTP_PORT$SMTP_USER$SMTP_SENDER$SMTP_PASSWORD_FILE$TURNSTILE_SITE_KEY$TURNSTILE_SECRET_FILE" ]; then
	check SMTP_HOST '^[A-Za-z0-9.-]+$' 'a server name, without https://'
	check SMTP_PORT '^[0-9]{1,5}$' 'a number, for example 587'
	check SMTP_USER '^[^[:space:]]+$' 'one word'
	check SMTP_SENDER '^[^[:space:]@]+@[^[:space:]@]+$' 'an email address'
	check_secret SMTP_PASSWORD_FILE
	# The keys that Cloudflare gives for tests start with 1x, 2x, or 3x. They let every robot in, or nobody.
	check TURNSTILE_SITE_KEY '^0x[A-Za-z0-9_-]+$' 'the site key of a real widget, which starts with 0x'
	check_secret TURNSTILE_SECRET_FILE
	if [ -f "$TURNSTILE_SECRET_FILE" ]; then TURNSTILE_SECRET=$(tr -d '[:space:]' <"$TURNSTILE_SECRET_FILE"); fi
	if [ -n "$TURNSTILE_SECRET" ] && [[ $TURNSTILE_SECRET != 0x* || $TURNSTILE_SECRET == "$TURNSTILE_SITE_KEY" ]]; then
		problems+=("- TURNSTILE_SECRET_FILE must hold the secret key of a real widget, which starts with 0x. It is not the site key")
	fi
fi

bundle_id=$(sed -n '/^\[auth.external.apple\]/,/^\[/s/^client_id = "\(.*\)".*/\1/p' supabase/config.toml)
grep -q "PRODUCT_BUNDLE_IDENTIFIER = $bundle_id;" PoopPal.xcodeproj/project.pbxproj ||
	problems+=("- client_id in supabase/config.toml is not the bundle ID of the app")
[ ${#problems[@]} -eq 0 ] || stop "Fix this in $values first. Nothing was changed." "${problems[@]}"

# config.toml reads these. A choice without values is off.
export APPLE_SIGN_IN=false GOOGLE_SIGN_IN=false EMAIL_SIGN_IN=false
if [ -n "$APPLE_TEAM_ID" ]; then APPLE_SIGN_IN=true; fi
# The server accepts a login that Google made for one of these clients.
export GOOGLE_CLIENT_IDS="$GOOGLE_CLIENT_ID${GOOGLE_CLIENT_ID:+${GOOGLE_WEB_CLIENT_ID:+,}}$GOOGLE_WEB_CLIENT_ID"
export SMTP_HOST SMTP_USER SMTP_SENDER SMTP_PASSWORD="" SMTP_PORT="${SMTP_PORT:-587}" TURNSTILE_SECRET
if [ -n "$GOOGLE_CLIENT_IDS" ]; then GOOGLE_SIGN_IN=true; fi
if [ -n "$SMTP_HOST" ]; then
	EMAIL_SIGN_IN=true
	SMTP_PASSWORD=$(tr -d '\r\n' <"$SMTP_PASSWORD_FILE")
fi

# 3. Login and project

if ! supabase whoami >/dev/null 2>&1; then
	ask "You are not signed in to Supabase. Sign in now?" || stop "Sign in first. Nothing was changed."
	supabase login
fi
projects=$(supabase projects list --output-format json) || stop "Supabase did not answer. Nothing was changed."
project=$(json '(p => p && `${p.name} (${p.ref}, ${p.region})`)(d.projects.find(p => p.ref === ref))' <<<"$projects")
[ -n "$project" ] || stop "Your Supabase account has no project $PROJECT_REF. Nothing was changed."

remote="--remote=$PROJECT_REF"
keys=$(supabase projects api-keys "$remote" --output-format json) || stop "The API keys could not be read. Nothing was changed."
[ -n "$(json 'd.keys.some(k => k.type === "secret" && k.name === "default")' <<<"$keys")" ] ||
	stop "The project has no secret key named \"default\", and the functions need one." \
		"Create it in the dashboard under Settings > API Keys. Nothing was changed."
publishable_key=$(json 'd.keys.find(k => k.type === "publishable")?.api_key' <<<"$keys")
[ -n "$publishable_key" ] ||
	stop "The project has no publishable key. Create one in the dashboard under Settings > API Keys. Nothing was changed."

echo
echo "This script changes the Supabase project: $project"
echo "App: $bundle_id"
if $APPLE_SIGN_IN; then
	echo "Apple sign-in and notifications: on"
else
	echo "Apple sign-in and notifications: off, because the Apple values are empty in $values. Only the web app works."
fi
if $GOOGLE_SIGN_IN; then
	echo "Google sign-in: on, for ${GOOGLE_CLIENT_ID:+the iPhone app}${GOOGLE_CLIENT_ID:+${GOOGLE_WEB_CLIENT_ID:+ and }}${GOOGLE_WEB_CLIENT_ID:+the web app}"
else
	echo "Google sign-in: off, because both Google values are empty in $values"
fi
if $EMAIL_SIGN_IN; then
	echo "Email sign-in: on. $SMTP_HOST sends the codes, after Cloudflare checked for robots."
else
	echo "Email sign-in: off, because the SMTP and Turnstile values are empty in $values"
fi
ask "Is this the right project? Yes links this folder to it." || exit 0
supabase link --project-ref "$PROJECT_REF"

# 4. Changes

skipped=""
skip() { skipped="${skipped:+$skipped, }$1"; }

echo
echo "Step 1 of 5: settings"
status=0
supabase config diff "$remote" --exit-code || status=$?
case $status in
	0)
		echo "The settings look the same. But this check cannot see a new password or secret, or a new text of an email."
		if ask "Send the settings to $project again?"; then supabase config push "$remote" --yes; fi
		;;
	2) if ask "Send these settings to $project?"; then supabase config push "$remote" --yes; else skip settings; fi ;;
	*) stop "The settings could not be compared. Nothing after the link was changed." ;;
esac

echo
echo "Step 2 of 5: database"
supabase db push "$remote" --dry-run
if ask "Apply the migrations listed above, if any, to $project?"; then supabase db push "$remote" --yes; else skip database; fi

echo
echo "Step 3 of 5: secrets"
apple_secrets="APPLE_TEAM_ID APPLE_BUNDLE_ID APPLE_SIGN_IN_KEY_ID APPLE_SIGN_IN_KEY APNS_KEY_ID APNS_KEY"
if ! $APPLE_SIGN_IN; then
	saved=$(supabase secrets list "$remote" --output-format json) || stop "The secrets could not be read. The steps after this one were not done."
	if ! grep -q '"APNS_KEY"' <<<"$saved"; then
		echo "The functions need no secrets without Apple."
	elif ask "The Apple keys from before are still on the server. Remove these 6 secrets, so notifications stop? $apple_secrets"; then
		# Not in quotes, because each name is its own argument.
		supabase secrets unset $apple_secrets "$remote" --yes
	else
		echo "Notifications stay on, because the server still has the Apple keys."
	fi
elif echo "$apple_secrets" &&
	ask "Set these 6 secrets for the functions of $project? Old values are replaced."; then
	# A file, because other programs on this computer can see the arguments of a command.
	secrets=$(mktemp)
	trap 'rm -f "$secrets"' EXIT
	{
		echo "APPLE_TEAM_ID=$APPLE_TEAM_ID"
		echo "APPLE_BUNDLE_ID=$bundle_id"
		echo "APPLE_SIGN_IN_KEY_ID=$APPLE_SIGN_IN_KEY_ID"
		echo "APPLE_SIGN_IN_KEY=\"$(tr -d '\r' <"$APPLE_SIGN_IN_KEY_FILE")\""
		echo "APNS_KEY_ID=$APNS_KEY_ID"
		echo "APNS_KEY=\"$(tr -d '\r' <"$APNS_KEY_FILE")\""
	} >"$secrets"
	supabase secrets set "$remote" --env-file "$secrets" --yes
	rm -f "$secrets"
else
	skip secrets
fi

echo
echo "Step 4 of 5: functions"
if ask "Deploy delete-account and notify-friends to $project?"; then
	supabase functions deploy delete-account notify-friends "$remote" --use-api --yes
	# The function can only give this answer after it read the address and the secret key that Supabase provides.
	for function in delete-account notify-friends; do
		answer=$(curl -s --max-time 30 --retry 3 -X POST "https://$PROJECT_REF.supabase.co/functions/v1/$function" \
			-H "apikey: $publishable_key" -H "Authorization: Bearer $publishable_key") || true
		[ "$answer" = '{"error":"not_signed_in"}' ] ||
			stop "$function was deployed, but it does not answer as expected. Look at its logs in the dashboard."
		echo "$function works."
	done
else
	skip functions
fi

echo
echo "Step 5 of 5: login history"
echo "Supabase can save each login in the database, with the person's email. Only the dashboard can turn this off:"
echo "open the project, go to Authentication > Audit Logs, and turn off \"Write audit logs to the database\"."
# Rows of accounts that no longer exist mean that the cleanup in the first migration failed.
if history=$(supabase db query "$remote" --read-only --output-format json "
	select to_char(max(a.created_at) at time zone 'UTC', 'YYYY-MM-DD HH24:MI') as newest,
		count(*) filter (where not exists (
			select 1 from auth.users u where u.id::text in (a.payload ->> 'actor_id', a.payload -> 'traits' ->> 'user_id')
		)) as left_over
	from auth.audit_log_entries a") &&
	newest=$(json '(d.rows ?? d)[0].newest' <<<"$history" 2>/dev/null) &&
	left_over=$(json 'Number((d.rows ?? d)[0].left_over)' <<<"$history"); then
	if [ -n "$newest" ]; then
		echo "The database holds login history. The newest entry is from $newest UTC. It must not get newer after you turn this off."
	else
		echo "The database holds no login history now. If nobody has signed in yet, run this script again after the first sign-in."
	fi
	if [ -n "$left_over" ]; then
		echo "WARNING: $left_over of these entries belong to deleted accounts. Search the Postgres logs for \"login history\" to find out why."
	fi
else
	echo "The login history could not be checked."
fi

# 5. The app

app_lines() {
	printf 'SUPABASE_URL = https:/$()/%s.supabase.co\nSUPABASE_PUBLISHABLE_KEY = %s\n' "$PROJECT_REF" "$publishable_key"
	if [ -n "$GOOGLE_CLIENT_ID" ]; then echo "GOOGLE_CLIENT_ID = $GOOGLE_CLIENT_ID"; fi
	if $EMAIL_SIGN_IN; then printf 'EMAIL_SIGN_IN = YES\nTURNSTILE_SITE_KEY = %s\n' "$TURNSTILE_SITE_KEY"; fi
}
echo
if [ -f "$app_settings" ]; then
	echo "$app_settings exists already, so it was not changed. The app needs these lines in it:"
	app_lines
elif ask "Write the address, the publishable key, and the sign-in choices to $app_settings, so the app uses $project?"; then
	app_lines >"$app_settings"
	echo "Done. Git ignores this file."
fi
if $EMAIL_SIGN_IN && ! grep -qE '^[[:space:]]*INVITE_DOMAIN[[:space:]]*=[[:space:]]*[^[:space:]/]' "$app_settings" 2>/dev/null; then
	echo "The app still hides the email choice, because the check for robots needs the domain of your website."
	echo "Add this line to $app_settings, without https://: INVITE_DOMAIN = <domain>"
fi
echo
echo "The web app needs these lines in settings.txt in the PoopPal-website repository, and not in the website folder here:"
printf 'SUPABASE_URL = https://%s.supabase.co\nSUPABASE_KEY = %s\nGOOGLE_WEB_CLIENT_ID = %s\n' "$PROJECT_REF" "$publishable_key" "$GOOGLE_WEB_CLIENT_ID"
printf 'EMAIL_SIGN_IN = %s\nTURNSTILE_SITE_KEY = %s\n' "$($EMAIL_SIGN_IN && echo on || echo off)" "$TURNSTILE_SITE_KEY"
echo
if [ -n "$skipped" ]; then
	echo "You skipped: $skipped"
	echo "The server does not work until each step was done once. Run this script again for the missing steps."
fi
echo "Finished. To change something later, run this script again."
