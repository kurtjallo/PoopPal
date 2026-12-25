# Name options

The owner chooses the name. Nothing in the project is renamed yet.

"PoopPal" cannot stay. On December 24, 2026 the App Store in the US and the UK listed "Poop Pal", "PoopPal: Poop AI Tracker", "PoopPal: Poop & Bowel Tracker", and "Poop Pal: Health Poop".

## First choice: Loobara

"Loo" is a toilet and "bara" is the end of "capybara". Say it "loo-BAR-ah".

- It hints at the subject without saying it. The name under the icon stays private when someone else sees the phone.
- It is 7 letters, and it is spelled the way it sounds.
- We found no app with this name or a close one, and both domains were free.

Main weakness: "loo" is a British word. Most Americans know it, but few use it. The App Store subtitle can explain the app, for example "Private poop tracker".

Second choice: **Tummybara**. It is clear everywhere, but it sounds a little younger and says "stomach" more than "poop".

## All candidates

Checked on December 24, 2026. "Free" means that the public domain registry had no record of it.

| Name | For | Against | Same name on the App Store (US, UK, Canada) | .com | .app |
|---|---|---|---|---|---|
| **Loobara** | Short, private, fits the character | "Loo" is British | None found | Free | Free |
| **Tummybara** | Friendly, clear | Sounds a little young | None found | Free | Free |
| **Barabuddy** | Friendly, keeps the "pal" idea | Says nothing about the subject | None found | Free | Free |
| **Barabud** | Short, private | Sounds close to BarBud, a nightlife app | None found, but see BarBud | Free | Free |
| **Capybowl** | Capybara, toilet bowl, and bowel | Sounds like a food app. Many apps are named after bowls | None found | Free | Free |
| **Capythrone** | Funny for adults | Sounds like a game | None found | Free | Free |
| **Capyflush** | Says what it is | Less private. Other poop apps use "flush" | None found | Free | Free |
| **Capybud** | Easy, friendly | The .com is taken. "Bud" can also mean cannabis | None found | Registered in 2024 | Free |

Many apps already start with "Capy" or "Capybara", mostly games. A name with "bara" at the end stands out more.

We dropped these because an app already has the name: Capy Plop, CapyGo, Looby, BaraLog, and Ploppy (a plop tracker). We dropped Capyloo, Caploo, Capylog, Loolog, and Loopal because both domains were registered.

## How we checked, and what it does not prove

- **App Store:** Apple's public search, `https://itunes.apple.com/search?term=<name>&entity=software&country=<us, gb, or ca>`. We searched each candidate as one word and as two words. We compared the names in up to 50 results, ignoring spaces and capital letters.
- **Domains:** the public registry records (RDAP) from Verisign for `.com` and Google for `.app`.
- **Web:** one general search each for Loobara, Tummybara, and Barabud. It found no product with those exact names.

**A free result does not reserve a name.** Someone can take it today. Apple's search also misses names that a developer has reserved but not published. Only App Store Connect shows whether Apple accepts a name.

**This is not a trademark check.** Nobody has searched trademark registers. Ask a trademark lawyer before you spend money on a name.

## What changes when you choose a name

| What | Where | After the first App Store upload |
|---|---|---|
| Name on the App Store | App Store Connect, 30 characters at most | You can change it with a new version |
| Name under the icon | `INFOPLIST_KEY_CFBundleDisplayName` in `PoopPal.xcodeproj/project.pbxproj`, twice | Easy, with an app update |
| Name in the app | `DeleteAccountView.swift`, `LogExport.swift`, and `SettingsView.swift` in `PoopPal/Settings/` | Easy, with an app update |
| **Bundle ID** `com.kurtjallo.PoopPal` | The project file (app and tests), the Apple Developer portal, and the server and website rows below | **Cannot change** |
| **URL scheme** `com.kurtjallo.pooppal` | `Config/Info.plist`, `InviteLink.swift`, `InviteLinkTests.swift`, `website/public/i/invite.js`, `website/README.md` | Hard. Older app versions do not open the new links |
| **Website domain** | `INVITE_DOMAIN` in `Config/Local.xcconfig`, the `[[DOMAIN]]` placeholders, and Associated Domains | Hard. Installed apps and sent links use the old domain, so you must keep it running |
| Website text | `website/public/`, with the command in `website/README.md` | Easy |
| Website link file | The bundle ID in `website/public/.well-known/apple-app-site-association` | Changes only with the bundle ID |
| Server settings | `client_id` in `supabase/config.toml`, and the secret `APPLE_BUNDLE_ID` | Change only with the bundle ID |
| Server project name | `project_id` in `supabase/config.toml`. Used on your own computer | Easy |
| Repository | The GitHub name, the links in `README.md`, and your local Git address | Easy. GitHub forwards the old address |
| Code names | Xcode project, scheme, folders, `@testable import PoopPal`, and `.github/workflows/ci.yml` | Easy, and users never see them |

[Apple's documentation](https://developer.apple.com/help/app-store-connect/reference/app-information) says that the bundle ID cannot change after you upload a build. A new bundle ID means a separate app: people must install it again, and a log without an account does not move over.

Users rarely see the bundle ID, so `com.kurtjallo.PoopPal` can stay if you do not mind the old name there. If you do mind, change it **before the first upload**, together with the URL scheme. `website/check-placeholders.sh` and `website/README.md` assume that it stays, so update both if it changes.

## Order of steps

1. Choose a name, and ask a lawyer to check trademarks.
2. Decide if the bundle ID changes too.
3. Create the app in App Store Connect. This is the first real test of the name.
4. Register the domain.
5. Change the project, the website, and the server settings.
6. Upload the first build.
