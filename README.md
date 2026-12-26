# PoopPal

A private poop tracker for iPhone. You log a poop in a few taps, see your own patterns, and choose what each friend can see.

## Run the app

1. Install Xcode 26 or later. A build for the App Store needs 26.2 or later.
2. Open `PoopPal.xcodeproj`.
3. Choose an iPhone simulator, and then press **Run**.

To run the tests from a terminal:

```sh
xcodebuild test -project PoopPal.xcodeproj -scheme PoopPal -destination 'platform=iOS Simulator,name=iPhone 17'
```

### Accounts are optional

A new copy of the project has no server. The app then works without accounts, and Settings says that they are not available yet.

To use a server, run `supabase/setup.sh`. [The server guide](supabase/README.md) lists what you need first. The script also offers to create `Config/Local.xcconfig`, which Git ignores:

```
SUPABASE_URL = https:/$()/<project-ref>.supabase.co
SUPABASE_PUBLISHABLE_KEY = <publishable-key>
```

To also show Google, or an email and password, add `GOOGLE_CLIENT_ID = <client-id>` or both `EMAIL_SIGN_IN = YES` and `TURNSTILE_SITE_KEY = <site-key>`. The email choice also needs `INVITE_DOMAIN`. The server needs its own values first. [The server guide](supabase/README.md#turn-on-google-and-email) explains them.

Keep the `$()`. Without it, Xcode reads `//` as the start of a comment. To run on a real iPhone, you need a paid Apple Developer account, because Sign in with Apple requires one.

Invite links open the app directly until you have a website. When you have one, add `INVITE_DOMAIN = <domain>` to the same file, without `https://`. This also shows the privacy policy and support links in Settings. [The website guide](website/README.md) explains the other steps.

To test the app against a complete Supabase on your Mac, start Docker, and then run `deno run -A supabase/tests/local-stack.mjs`. [The server guide](supabase/README.md#test-the-app-against-a-complete-supabase) explains it.

## Find your way around

| Path | Contents |
|---|---|
| `PoopPal/` | The app |
| `PoopPalTests/` | The tests |
| `Config/` | Server address, Apple permissions, and `Info.plist` |
| `docs/system-design.md` | How the app works, and why |
| `supabase/` | The database, server functions, and [setup steps](supabase/README.md) |

Xcode adds new files in `PoopPal/` and `PoopPalTests/` to the project automatically.

## Tickets

[GitHub issues](https://github.com/kurtjallo/PoopPal/issues) track the work. Each title starts with an ID, such as `POOP-001`. Start the branch name and the pull request title with the same ID.
