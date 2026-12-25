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

## Read reports

Reports appear in the `reports` table in the Supabase dashboard. The app cannot read them.
