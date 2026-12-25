#!/bin/sh
# Fails while the site still contains a [[PLACEHOLDER]] or the working name.
# The bundle ID com.kurtjallo.PoopPal is allowed, because it stays the same after a rename.
cd "$(dirname "$0")/public" || exit 2
grep -rnE '\[\[[A-Z_]+\]\]|(^|[^.])PoopPal' .
case $? in
	0) echo "Not ready: replace everything listed above." >&2; exit 1 ;;
	1) echo "Ready: no placeholders left." ;;
	*) echo "The check could not read the site." >&2; exit 2 ;;
esac
