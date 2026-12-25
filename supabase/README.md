# Server

Supabase runs the database, the login, and two server functions.

| Path | Contents |
|---|---|
| `migrations/` | The database. This is the only copy of the schema |
| `functions/delete-account/` | Cancels the Apple login, then deletes the account |
| `functions/notify-friends/` | Sends notifications through Apple (APNs) |
| `tests/` | Privacy checks, function tests, and a test of the app against a complete Supabase |
| `setup.sh` | Sets up the real project |

## Run the tests

Install [Deno](https://deno.com), and then run:

```sh
deno run -A supabase/tests/privacy.mjs
deno test -A supabase/tests
```

The tests need no Supabase or Apple account.

`races.mjs` checks what happens when two phones do something at the same moment, for example when one person blocks another who accepts an invite. It needs an empty Postgres. With Docker:

```sh
docker run --rm -d --name pooppal-races -e POSTGRES_PASSWORD=postgres -p 127.0.0.1:54399:5432 postgres:17
until docker exec pooppal-races pg_isready -q -h 127.0.0.1; do sleep 1; done
deno run -A supabase/tests/races.mjs postgresql://postgres:postgres@127.0.0.1:54399/postgres
docker rm -f pooppal-races
```

`deno run -A supabase/tests/web-api.mjs` runs the app's calls against only the database and its web API. It needs Docker and Xcode.

## Test the app against a complete Supabase

This runs the privacy checks, the race checks, and the app's own code against the real database, web API, login service, and functions, all on your Mac. It takes about 2 minutes.

1. Install Xcode, Deno, and [Node.js](https://nodejs.org) 20 or later. You do not need to install the Supabase CLI.
2. Start Docker. The first run downloads about 1 GB.
3. From the root of this repository, run:

	```sh
	deno run -A supabase/tests/local-stack.mjs
	```

	To use a simulator other than `iPhone 17`, add its name in quotes.

The last line says whether the checks passed. The script then removes its containers, data, and temporary files, also after an error or Ctrl+C. It uses its own name and free ports, so it does not touch another local Supabase.

[`LocalStackTests.swift`](../PoopPalTests/LocalStackTests.swift) holds the checks of the app: consent, backup, a second phone, expired logins, a lost connection, friends, account deletion, and notifications.

### How it signs in without Apple

Only Apple is fake. The script starts a small server that answers as `appleid.apple.com` and as Apple's notification service, but only inside the private network of the test containers. The two containers that call Apple are told to trust it.

This cannot weaken the real server. `config.toml` and the functions have no test setting. The test uses them as they are, and changes only the name and ports in a temporary copy. The certificate and keys are new for each run and are deleted afterward.

## Set up the real server

You need a paid Apple Developer account and [Node.js](https://nodejs.org) 20 or later.

1. In the Apple Developer portal, open the app's identifier. Turn on **Sign in with Apple** and **Push Notifications**.
2. Under **Keys**, create one key for Sign in with Apple and one for APNs. The APNs key must work for both Sandbox and Production. Apple lets you download each `.p8` file only once. Keep both files out of Git.
3. Create a Supabase project. Choose the region with care, because a project cannot move to another one later. Save the database password for step 7. Choose a paid plan before other people use the app: [Supabase pauses a free project](https://supabase.com/docs/guides/platform/free-project-pausing) that few people use for a week, and the backup then stops. Under **Settings > API Keys**, check that a secret key named `default` exists.
4. If the bundle ID changes, update `client_id` in `config.toml`.
5. Run this. The first time, it creates `supabase/.env.setup`, which Git ignores. Fill in that file, and then run it again:

	```sh
	supabase/setup.sh
	```

6. Turn off the login history. In the Supabase dashboard, go to **Authentication > Audit Logs** and turn off **Write audit logs to the database**. Neither the script nor `config.toml` can change this switch. After the first sign-in, run the script again to check it.
7. Check the privacy rules on the real database, before anyone signs in. In the dashboard, select **Connect**, and copy the address of the **Session pooler**. Put the database password in it. Under **Database > Settings > SSL Configuration**, download the certificate. It proves that the checks talk to the real server. Then run this with the path of the certificate, paste the address, and press Return. The terminal does not show the address:

	```sh
	(export POOPPAL_DATABASE_CERT=~/Downloads/prod-ca-2021.crt; read -rs POOPPAL_DATABASE_URL; export POOPPAL_DATABASE_URL; deno run -A supabase/tests/privacy.mjs)
	```

	The first line must name your database, and the last line must be `ALL PASSED`. The checks add test people and undo everything at the end. They refuse to run on a project that has users.

The script shows which project it will change, and asks before each step. It connects the project, sends the settings and the database, sets the secrets, deploys the functions, and checks that they answer. It never shows a secret. You can run it again at any time, for example after you change a function.

The app gets the project URL and the **publishable** key. Both are safe to include in the app. Never put the secret key in the app.

Supabase gives the functions [`SUPABASE_URL` and `SUPABASE_SECRET_KEYS`](https://supabase.com/docs/guides/functions/secrets#default-secrets). Do not set them yourself.

If you use the CLI without the script, add `--remote` to `supabase db push`. Without it, the command changes only a database on your computer.

### What account deletion removes

Deleting an account removes every row about that person from the database, except reports that others made about them. The database deletes each of those one year after it was made (the nightly `forget-old-reports` job of `pg_cron`). It also removes any login history from before you turned it off. If the history cannot be removed, the account is still deleted. The Postgres logs then show a warning, and `setup.sh` counts the rows that are left.

Two copies outside the database stay for a limited time, and the app cannot delete them:

- Supabase's own service logs, which can hold the person's email and user ID
- Database backups, if your plan has them

[Your Supabase plan](https://supabase.com/pricing) decides how long. The privacy policy must say so.

Check this once on the real project. Sign in with a test account, log something, delete the account in the app, and then run `supabase/setup.sh` again. Step 5 must show no entries of deleted accounts.

## Test invites and notifications on real iPhones

A simulator cannot receive real notifications or open links from a website. You need two iPhones, two Apple Accounts, the server above, and the website with its domain. In the Apple Developer portal, turn on **Associated Domains** and **Push Notifications** for the app.

1. Set `INVITE_DOMAIN` in `Config/Local.xcconfig`, and then run the app from Xcode on both phones.
2. On phone A, tap **Invite a friend** and send the link to phone B in Messages. On phone B, tap the link. The app must open and ask before it adds the friend. Tap the same link again: it must say that the invite does not work.
3. Send a new link. On phone B, open it in Safari, and then tap **Open in PoopPal**. The app must open and ask again.
4. On phone B, turn on notifications on the Friends tab, and then lock the phone. On phone A, log a poop. Phone B must show "You have an update from" and the name, and nothing else. Tap it: the Friends tab must open with the new time.
5. On phone A, edit that log. Phone B must stay silent.
6. Wait 5 minutes between two logs, because the server sends at most one notification in that time. Turn off **Friend updates** on phone B and log again on phone A. Then turn it on, sign out on phone B, and log again. Phone B must stay silent both times.
7. Repeat step 4 with a TestFlight build on phone B. Xcode builds use Apple's Sandbox service, and TestFlight and App Store builds use Production. In the `push_tokens` table, `sandbox` must be true for the first and false for the second.

## Read reports

Reports appear in the `reports` table in the Supabase dashboard. The app cannot read them.
