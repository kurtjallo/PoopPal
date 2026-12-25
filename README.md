# PoopPal

A private poop tracker for iPhone. You log a poop in a few taps, see your own patterns, and choose what each friend can see.

"PoopPal" is a working name. Another app on the App Store already uses it.

## Run the app

1. Install Xcode 26 or later.
2. Open `PoopPal.xcodeproj`.
3. Choose an iPhone simulator, and then press **Run**.

To run the tests from a terminal:

```sh
xcodebuild test -project PoopPal.xcodeproj -scheme PoopPal -destination 'platform=iOS Simulator,name=iPhone 17'
```

## Find your way around

| Path | Contents |
|---|---|
| `PoopPal/` | The app |
| `PoopPalTests/` | The tests |
| `docs/system-design.md` | How the app works, and why |
| `supabase/` | The database, server functions, and [setup steps](supabase/README.md) |

Xcode adds new files in `PoopPal/` and `PoopPalTests/` to the project automatically.

## Tickets

[GitHub issues](https://github.com/kurtjallo/PoopPal/issues) track the work. Each title starts with an ID, such as `POOP-001`. Start the branch name and the pull request title with the same ID.
