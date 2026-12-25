#!/bin/sh
# Builds the site, runs every check, asks, and then puts the site online. See website/README.md.
set -eu
cd "$(dirname "$0")"
port=8788
wrangler() { npx --yes wrangler@4 "$@"; }

node build.mjs
node --test tests/*.test.mjs
domain=$(node settings.mjs DOMAIN)
project=$(node settings.mjs PAGES_PROJECT)

# Cloudflare's own local server uses the same rules for headers and paths as the real one.
echo "Checking the built site on this computer"
if curl -s -o /dev/null "http://127.0.0.1:$port/"; then
	echo "Something else uses port $port. Stop it, and then try again." >&2
	exit 1
fi
log=$(mktemp)
wrangler pages dev dist --ip 127.0.0.1 --port "$port" >"$log" 2>&1 &
server=$!
stop_server() {
	# npx starts the real server as a child, so stop the children first.
	for child in $(pgrep -P "$server" || true); do pkill -P "$child" || true; kill "$child" 2>/dev/null || true; done
	kill "$server" 2>/dev/null || true
	rm -f "$log"
}
trap stop_server EXIT
trap 'exit 130' INT TERM
tries=0
until curl -s -o /dev/null "http://127.0.0.1:$port/"; do
	tries=$((tries + 1))
	if [ "$tries" -ge 60 ] || ! kill -0 "$server" 2>/dev/null; then
		cat "$log" >&2
		echo "The local server did not start." >&2
		exit 1
	fi
	sleep 1
done
node check.mjs "http://127.0.0.1:$port"
stop_server
trap - EXIT

cat <<END

Ready to publish website/dist
  Cloudflare Pages project: $project
  Domain:                   https://$domain
  Version:                  $(git rev-parse --short HEAD 2>/dev/null || echo unknown)$(test -z "$(git status --porcelain . 2>/dev/null)" || echo ", plus changes that are not committed")

This makes the site public. A lawyer must review the privacy policy first.
END
printf 'Type the domain to publish, or press Return to stop: '
read -r answer || answer=
if [ "$answer" != "$domain" ]; then
	echo "Nothing was published."
	exit 1
fi

# Without --branch, Wrangler uses the current Git branch, and the real site would not change.
wrangler pages deploy dist --project-name "$project" --branch main --commit-dirty=true

echo "Checking https://$domain"
for wait in 5 10 20 0; do
	if result=$(node check.mjs "https://$domain" 2>&1); then
		echo "$result"
		echo "The app needs this line in Config/Local.xcconfig: INVITE_DOMAIN = $domain"
		exit 0
	fi
	sleep "$wait"
done
echo "$result" >&2
cat >&2 <<END
The files are uploaded, but https://$domain does not pass the checks.
If this is the first time, add the domain to the project in the Cloudflare dashboard, and wait until it is active.
Then check again: node website/check.mjs https://$domain
END
exit 1
