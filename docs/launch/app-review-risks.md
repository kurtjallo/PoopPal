# What App Review could reject

A strict read of the code on December 24, 2026, against the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (last updated October 16, 2026). This is our own check. Apple decides.

**Blocker** means that Apple's text asks for it, or that the upload fails. **Likely** means that a strict reviewer has a clear reason. **Possible** means that it depends on the reviewer.

## Blockers

| | Problem | Evidence | Guideline | Fix |
|---|---|---|---|---|
| 1 | The app has no link to the privacy policy | `PrivacyView` in `PoopPal/Settings/PrivacyPoints.swift` holds text only. No link to our site exists in the app | 5.1.1(i): a link "within the app in an easily accessible manner" | Add a link in Settings > Privacy after POOP-013 is live. **Not fixed here**, because Settings has another owner and the address does not exist yet |
| 2 | **Fixed:** the app had no icon | `AppIcon.appiconset` now holds light, dark, and tinted pictures | 2.1(a) | Done in POOP-014. The check for the finished file in [README.md](README.md) looks for the icon too |
| 3 | The name belongs to another app | Display name, website, export file, delete screen | 4.1(c), 2.3.7 | POOP-014. Then replace the name in `project.pbxproj` (`CFBundleDisplayName`), `SettingsView.swift:63`, `DeleteAccountView.swift:103`, and `LogExport.swift:12` |
| 4 | A release without server settings shows "Accounts are not available yet" | `SettingsView.swift`, and `Config/PoopPal.xcconfig` is empty by default | 2.1(a): no placeholder text | Archive with a complete `Config/Local.xcconfig`. [README.md](README.md) has a check for the finished file |
| 5 | The website is not live, and it says that the app cannot be downloaded | `website/settings.txt` has no domain yet, and the pages say this until `APP_STORE_LINK` is filled in | 1.5, 2.1(a), 5.1.1(i) | POOP-013. Follow [the website guide](../../website/README.md) |
| 6 | A reviewer cannot test friends alone | Friends need two accounts, and an invite ends after 48 hours | 2.1(a): full access for the reviewer | The test friend in [app-store.md](app-store.md) solves this without a code change |

## Likely

| | Problem | Evidence | Guideline | Fix |
|---|---|---|---|---|
| 7 | The app never reminds people to ask a doctor before a medical decision | Only the message cards mention a doctor. A person without a card sees no reminder. The website has one, and the app does not | 1.4.1: "Apps should remind users to check with a doctor" | Add one line to the first screen and to Settings > About. The doctor should choose the words |
| 8 | An individual may not be allowed to submit this app | The app stores health data | 5.1.1(ix): apps that "require sensitive user information should be submitted by a legal entity" | Decide between a company and an individual account before you pay Apple. See [README.md](README.md) |
| 9 | Nothing filters names | `DisplayName.swift` and the `profiles` table check only the length and control characters | 1.2: "a method for filtering objectionable material" | Check new names against a small word list on the server |
| 10 | The app shows no way to contact us | No email or support link in the app. It exists only on the planned website | 1.2: "published contact information", 1.5 | Add a Support link next to the privacy link |
| 11 | Backup uses Apple's iCloud picture, but the backup is not in iCloud | `AccountSection.swift:37` uses `icloud.and.arrow.up`. A reviewer could think that health data goes to iCloud | 5.1.3(ii) forbids health data in iCloud. Apple also [limits symbols](https://developer.apple.com/design/human-interface-guidelines/sf-symbols) that show its own features. Check this one in the SF Symbols app | Use `arrow.up.doc` or `externaldrive`, which the Privacy screen already uses |
| 12 | The consent screen does not list everything | `PrivacyPoints` leaves out friends, sharing levels, blocks, reports, and the IP address of each login. It says "our hosting company" without a name | 5.1.1(ii), 5.1.2(i): "clearly disclose where personal data will be shared with third parties" | Add them, and name Supabase. The lawyer should read the new text |

## Possible

| | Problem | Evidence | Guideline | Fix |
|---|---|---|---|---|
| 13 | A notification can still reveal the topic | The text is neutral, but iOS shows the app's name and icon next to it. "PoopPal" on a lock screen says enough | 4.5.4: no "sensitive personal or confidential information" | Think about this when you choose the name. Notifications are optional, which helps |
| 14 | The app asks for a name after Sign in with Apple | `NameStep` in `SignInView.swift`. Apple sends the name only the first time, so a returning person can see an empty field | 5.1.1(iii), (x) | The reviewer notes explain it. The name is needed for friends only, so the app could ask later |
| 15 | The app could count as a medical app | Messages about symptoms, with some limits from our judgment | 1.4.1 | Signed doctor review, sources in the app (done), and the lawyer's device answer |
| 16 | The age question proves nothing | `AdultGate.swift`: "No" and then "Go back" lets anyone choose "Yes" | 2.3.6, and local law | 18+ rating. The lawyer decides about the Declared Age Range API |
| 17 | A little data can reach iCloud backup | `notYetDay`, the 18+ answer, and the notification choice are in user defaults, which iOS backs up. `notYetDay` says that you had not pooped yet on one day | 5.1.3(ii) | Keep `notYetDay` in the log's folder, or accept the small risk |
| 18 | Reports have no reader | Reports wait in a database table, and nothing alerts the team | 1.2: "timely responses to concerns" | Name a person and a response time. Set a daily reminder, or send an email for each report |
| 19 | A person can remove reports about them | Deleting an account also deletes every report about it (`reports.reported_id ... on delete cascade`). Blocks go too, so a new account starts clean | 1.2 | Lawyer first, because keeping data after deletion has its own limits |
| 20 | Poop pictures could offend | Drawings only, no photos. Red and black options exist | 1.1, 2.3.8 | Brown only in screenshots |
| 21 | The version is `0.1.0` | `project.pbxproj` | 2.2: no betas on the App Store | Use `1.0` for the release |
| 22 | The app can open on an iPad in iPhone size | `TARGETED_DEVICE_FAMILY = 1`, portrait only | 2.1(a) | Open every screen once on an iPad before you submit |

## What already looks right

- The main features need no account (5.1.1(v)).
- Account deletion is in the app, asks once more, and also cancels the Apple login (5.1.1(v), [Apple's page](https://developer.apple.com/support/offering-account-deletion-in-your-app/)).
- Sign in with Apple is the only login, so 4.8 asks for no second one.
- The log folder stays out of iCloud backup (5.1.3(ii)). Test this on a real iPhone.
- There are ways to report and block a person (1.2).
- Notifications are optional, and the app explains them before iOS asks (4.5.4).
- No ads, analytics, or tracking, so no tracking question is needed (5.1.2).
- The app asks for no camera, photos, contacts, or location, so it needs no purpose texts.
- Each health message links to its source.

## Fixed in this change

- Added the missing privacy manifest. Without its user defaults reason, App Store Connect refuses the upload.
- Added the encryption key, so each upload skips that question.
