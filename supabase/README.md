# Server

Supabase runs the database, the login, and two server functions.

| Path | Contents |
|---|---|
| `migrations/` | The database. This is the only copy of the schema |
| `functions/delete-account/` | Cancels the Apple login, then deletes the account |
| `functions/notify-friends/` | Sends notifications through Apple (APNs) |
| `functions/_shared/web.ts` | Lets the web app call both functions from its own address |
| `tests/` | Privacy checks, function tests, and a test of the app against a complete Supabase |
| `templates/` | The emails with the codes |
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

This runs the privacy checks, the race checks, and the app's own code against the real database, web API, login service, and functions, all on your Mac. It takes about 3 minutes.

1. Install Xcode, Deno, and [Node.js](https://nodejs.org) 20 or later. You do not need to install the Supabase CLI.
2. Start Docker. The first run downloads about 1 GB.
3. From the root of this repository, run:

	```sh
	deno run -A supabase/tests/local-stack.mjs
	```

	To use a simulator other than `iPhone 17`, add its name in quotes.

The last line says whether the checks passed. The script then removes its containers, data, and temporary files, also after an error or Ctrl+C. It uses its own name and free ports, so it does not touch another local Supabase.

[`LocalStackTests.swift`](../PoopPalTests/LocalStackTests.swift) holds the checks of the app: consent, backup, a second phone, Google, email and password, expired logins, a lost connection, friends, account deletion, and notifications. [`JourneyTests.swift`](../PoopPalTests/JourneyTests.swift) goes the whole way for Apple, Google, and email: sign up, log, sign out, a second phone, and delete.

[`attacks.mjs`](tests/attacks.mjs) tries to break in, at the same time: forged, expired, and stolen tokens, another person's rows, wrong Google logins, and wrong or old codes. It also asks for emails without a right token from the check for robots, and checks that none is sent. Last, it checks that no server log holds a token, a code, or a password.

This Supabase signs tokens with a key pair (ES256), as new projects do.

### How it works without Apple, Google, and Cloudflare

Only these three are fake. The script starts a small server that answers as `appleid.apple.com`, as `accounts.google.com`, as Apple's notification service, and as Cloudflare's check for robots (`challenges.cloudflare.com`), but only inside the private network of the test containers. The two containers that call them are told to trust it. The check for robots is on, as on the real server, and the fake Cloudflare accepts each token once. Emails go to a mailbox in the test, and never leave your computer. The test does not cover Google's own page. `SignInTests.swift` covers how the app handles its answers.

The test reads the key that signs the tokens of this local Supabase, to make an expired token. The real key never leaves Supabase.

This cannot weaken the real server. `config.toml` and the functions have no test setting. The test uses them as they are, fills in the same values as `setup.sh`, and changes only the name and ports in a temporary copy. The certificate and keys are new for each run and are deleted afterward.

## Set up the real server

You need [Node.js](https://nodejs.org) 20 or later. The iPhone app also needs a paid Apple Developer account. For the web app alone, skip steps 1, 2, and 4, and leave the five Apple values empty. `setup.sh` then leaves Apple sign-in and notifications off.

1. In the Apple Developer portal, open the app's identifier. Turn on **Sign in with Apple** and **Push Notifications**.
2. Under **Keys**, create one key for Sign in with Apple and one for APNs. The APNs key must work for both Sandbox and Production. Apple lets you download each `.p8` file only once. Keep both files out of Git.
3. Create a Supabase project. Choose the region with care, because a project cannot move to another one later. Save the database password for step 8. Choose a paid plan before other people use the app: [Supabase pauses a free project](https://supabase.com/docs/guides/platform/free-project-pausing) that few people use for a week, and the backup then stops. Under **Settings > API Keys**, check that a secret key named `default` exists.
4. If the bundle ID changes, update `client_id` in `config.toml`.
5. Run this. The first time, it creates `supabase/.env.setup`, which Git ignores. Fill in that file, and then run it again:

	```sh
	supabase/setup.sh
	```

6. Turn off the login history. In the Supabase dashboard, go to **Authentication > Audit Logs** and turn off **Write audit logs to the database**. Neither the script nor `config.toml` can change this switch. After the first sign-in, run the script again to check it.
7. Check which key signs the login tokens. In the dashboard, go to **Settings > JWT Keys**. The current key must be of the type **ECC (P-256)**. If it is the legacy shared secret, use the page to create a key and rotate to it, before anyone signs in.
8. Check the privacy rules on the real database, before anyone signs in. In the dashboard, select **Connect**, and copy the address of the **Session pooler**. Put the database password in it. Under **Database > Settings > SSL Configuration**, download the certificate. It proves that the checks talk to the real server. Then run this with the path of the certificate, paste the address, and press Return. The terminal does not show the address:

	```sh
	(export POOPPAL_DATABASE_CERT=~/Downloads/prod-ca-2021.crt; read -rs POOPPAL_DATABASE_URL; export POOPPAL_DATABASE_URL; deno run -A supabase/tests/privacy.mjs)
	```

	The first line must name your database, and the last line must be `ALL PASSED`. The checks add test people and undo everything at the end. They refuse to run on a project that has users.

### Turn on Google and email

Both are optional. Without their values, `setup.sh` leaves that choice off, and the app hides it.

**Google**

1. In the [Google Cloud console](https://console.cloud.google.com), create a project. Open **Google Auth Platform**, and fill in the **Branding** page: the name PoopPal, your support email, and the privacy policy of the website.
2. Under **Audience**, choose **External**, and publish the app. Until then, only test users can sign in. The app asks only for the name, email, and picture, so [Google does not need to review its data access](https://support.google.com/cloud/answer/13464323).
3. Under **Clients**, create a client of the type **iOS** with the bundle ID `com.kurtjallo.PoopPal`. It has no secret.
4. Put its client ID in `GOOGLE_CLIENT_ID` in `supabase/.env.setup`.
5. For the web app, create a second client of the type **Web application**. Under **Authorized redirect URIs**, add `https://<domain>/app/`, with the slash at the end. Put its client ID in `GOOGLE_WEB_CLIENT_ID`. Google also shows a secret for this client. The web app does not use it, so do not save it anywhere.

**Email and password**

1. Choose a service that sends emails with SMTP. Supabase's own service only sends to the members of your project's team. Accept the data processing agreement of the service, and turn off its tracking of opened emails and links.
2. Add your domain there, and the DNS records that it shows (SPF, DKIM, and DMARC). Without them, codes land in the spam folder.
3. Save the SMTP password in a file outside this repository. Put the path in `SMTP_PASSWORD_FILE`, and fill in the four other `SMTP_` values.
4. Name the service in the privacy policy and in `PrivacyPoints.swift` before people use it.
5. Create the check for robots. In the [Cloudflare dashboard](https://dash.cloudflare.com), open **Turnstile**, and add a widget. Choose the mode **Managed**, and add the domain of the website (`INVITE_DOMAIN`) as its hostname. Leave **pre-clearance** off. It is free, and the domain does not have to be on Cloudflare.
6. Put the site key in `TURNSTILE_SITE_KEY`. Save the secret key in a file outside this repository, and put the path in `TURNSTILE_SECRET_FILE`.

Then run `supabase/setup.sh` again, and send the settings. Last, put the same choices in `Config/Local.xcconfig` for the app. `setup.sh` shows the lines.

If the app always says "We could not check that you are a person", the domain in `INVITE_DOMAIN` is probably missing in the widget.

#### How the emails are protected

The server sends at most 600 emails an hour, for everyone together (`email_sent` in `config.toml`). After that, nobody gets a code for the rest of that hour. It sends one email each minute to the same person.

Each call that sends an email to someone who is not signed in needs a token from the check for robots: a sign-up, a new code, a forgotten password, and a login by email, which the app never uses. A sign-in with a password needs one too. Each token works once. Apple, Google, typing a code, and renewing a login need none. This comes from the source of the login service: `verifyCaptcha` in [`api.go`](https://github.com/supabase/auth/blob/v2.200.0/internal/api/api.go) and [`middleware.go`](https://github.com/supabase/auth/blob/v2.200.0/internal/api/middleware.go).

One way around the check is left, and Supabase has no setting for it. Someone who is signed in, for example with Google, can still make the login service send emails:

- They ask to change their email. The database refuses the change, but the login service sends its emails before that. The limit is 30 calls at once and then 30 in 5 minutes for each IP address (`sign_in_sign_ups`), so at most 390 in an hour.
- They ask for a code to confirm a change (`/reauthenticate`), once each minute, so 60 in an hour.

That is why the number is 600. One account on one connection can use 450, and at least 150 an hour stay for others. A new account needs one or two. Someone with more accounts or connections can still use up all of them. The logs of Supabase can show which account it is, and you can delete it in the dashboard.

Choose a plan of the email service that allows 600 emails an hour, and turn on its warning about high use. If its own limit is lower, that limit decides. A refused change of an email counts as one here, but it sends two emails. Raise the number when real people see "There were too many tries" at a sign-up.

Test both once with your own accounts. If you turn a choice off later, the people who used it cannot sign in anymore, and Apple does not bring their account back if they hid their email.

### What the script does

The script shows which project it will change, and asks before each step. It connects the project, sends the settings and the database, sets the secrets, deploys the functions, and checks that they answer. It never shows a secret. You can run it again at any time, for example after you change a function.

The app gets the project URL and the **publishable** key. Both are safe to include in the app. Never put the secret key in the app.

Supabase gives the functions [`SUPABASE_URL` and `SUPABASE_SECRET_KEYS`](https://supabase.com/docs/guides/functions/secrets#default-secrets). Do not set them yourself.

`config.toml` reads the Apple, Google, and email choices from the script. If you use the CLI without the script, it stops until you set them, for example with `export APPLE_SIGN_IN=false EMAIL_SIGN_IN=false GOOGLE_SIGN_IN=false SMTP_PORT=587`. Also add `--remote` to `supabase db push`. Without it, the command changes only a database on your computer.

### What account deletion removes

Deleting an account removes every row about that person from the database, except reports that others made about them. The database deletes each of those one year after it was made (the nightly `forget-old-reports` job of `pg_cron`). It also removes any login history from before you turned it off. If the history cannot be removed, the account is still deleted. The Postgres logs then show a warning, and `setup.sh` counts the rows that are left.

Two copies outside the database stay for a limited time, and the app cannot delete them:

- Supabase's own service logs, which can hold the person's email and user ID
- Database backups, if your plan has them

Your email service can also keep a record of the emails that it sent.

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
