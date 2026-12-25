# Server

Supabase runs the database, the login, and two server functions.

| Path | Contents |
|---|---|
| `migrations/` | The database. This is the only copy of the schema |
| `functions/delete-account/` | Cancels the Apple login, then deletes the account |
| `functions/notify-friends/` | Sends notifications through Apple (APNs) |
| `tests/` | Privacy checks and function tests |

## Run the tests

Install [Deno](https://deno.com), and then run:

```sh
deno run -A supabase/tests/privacy.mjs
deno test -A supabase/tests
```

The tests need no Supabase or Apple account.

## Set up the real server

You need a paid Apple Developer account and the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).

1. In the Apple Developer portal, open the app's identifier. Turn on **Sign in with Apple** and **Push Notifications**.
2. Under **Keys**, create one key for Sign in with Apple and one for APNs. The APNs key must work for both Sandbox and Production. Apple lets you download each `.p8` file only once. Keep both files out of Git.
3. Create a Supabase project. Under **Settings > API Keys**, check that a secret key named `default` exists.
4. If the bundle ID changes, update `client_id` in `config.toml`.
5. From the root of this repository, connect the project and send everything:

	```sh
	supabase login
	supabase link --project-ref <project-ref>
	supabase config push
	supabase db push
	supabase secrets set \
		APPLE_TEAM_ID=<team-id> \
		APPLE_BUNDLE_ID=com.kurtjallo.PoopPal \
		APPLE_SIGN_IN_KEY_ID=<key-id> \
		APPLE_SIGN_IN_KEY="$(cat <sign-in-key>.p8)" \
		APNS_KEY_ID=<key-id> \
		APNS_KEY="$(cat <apns-key>.p8)"
	supabase functions deploy
	```

6. Give the app the project URL and the **publishable** key. Both are safe to include in the app. Never put the secret key in the app.

Supabase gives the functions `SUPABASE_URL` and `SUPABASE_SECRET_KEYS`. Do not set them yourself.

## Test invites and notifications on real iPhones

A simulator cannot receive real notifications or open links from a website. You need two iPhones, two Apple Accounts, the server above, and the website with its domain. In the Apple Developer portal, turn on **Associated Domains** and **Push Notifications** for the app.

1. Set `INVITE_DOMAIN` in `Config/Local.xcconfig`, and then run the app from Xcode on both phones.
2. On phone A, tap **Add a friend** and send the link to phone B in Messages. On phone B, tap the link. The app must open and ask before it adds the friend. Tap the same link again: it must say that the invite does not work.
3. Send a new link. On phone B, open it in Safari, and then tap **Open in PoopPal**. The app must open and ask again.
4. On phone B, turn on notifications under the friends on the Today screen, and then lock the phone. On phone A, log a poop. Phone B must show "You have an update from" and the name, and nothing else. Tap it: the Today screen must open with the new time.
5. On phone A, edit that log. Phone B must stay silent.
6. Wait 5 minutes between two logs, because the server sends at most one notification in that time. Turn off **Friend updates** on phone B and log again on phone A. Then turn it on, sign out on phone B, and log again. Phone B must stay silent both times.
7. Repeat step 4 with a TestFlight build on phone B. Xcode builds use Apple's Sandbox service, and TestFlight and App Store builds use Production. In the `push_tokens` table, `sandbox` must be true for the first and false for the second.

## Read reports

Reports appear in the `reports` table in the Supabase dashboard. The app cannot read them.
