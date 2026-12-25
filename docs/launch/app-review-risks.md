# What App Review could reject

A strict read of the code on December 24, 2026, and again on December 25 after the redesign, against the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (last updated October 16, 2026). This is our own check. Apple decides.

**Blocker** means that Apple's text asks for it, or that the upload fails. **Likely** means that a strict reviewer has a clear reason. **Possible** means that it depends on the reviewer. New risks get the next free number, because other documents use the numbers.

## Blockers

| | Problem | Evidence | Guideline | Fix |
|---|---|---|---|---|
| 1 | **Fixed in the app:** it had no link to the privacy policy | **Privacy policy** is now in Settings, on the Privacy page, and on the consent screen (`Website.swift`). A build without `INVITE_DOMAIN` hides it, so there is never a dead link | 5.1.1(i): a link "within the app in an easily accessible manner" | Publish the website (POOP-013), and set `INVITE_DOMAIN` before you archive. The check for the finished file in [README.md](README.md) fails without it |
| 2 | **Fixed:** the app had no icon | `AppIcon.appiconset` now holds light, dark, and tinted pictures | 2.1(a) | Done in POOP-014. The check for the finished file in [README.md](README.md) looks for the icon too |
| 3 | Other apps use almost the same name | On December 25, 2026, Apple's search showed four live apps: [PoopPal: Poop & Bowel Tracker](https://apps.apple.com/us/app/id6755253178), [PoopPal: Poop AI Tracker](https://apps.apple.com/us/app/id6744962805), [Poop Pal: Health Poop](https://apps.apple.com/us/app/id6759993278), and [Poop Pal](https://apps.apple.com/us/app/id6754953607). None is called only "PoopPal". Only App Store Connect shows if the name can be used, and a trademark check has not been done | 4.1(c): no "product name" of another developer without approval | The owner keeps the name PoopPal. The lawyer answers question 40 in [legal-review.md](legal-review.md) before you submit |
| 4 | A release without server settings shows "Accounts are not available yet" and similar texts | `AccountSection.swift:27`, `FriendsView.swift:23`, and `AcceptInviteView.swift:52`. `Config/PoopPal.xcconfig` is empty by default | 2.1(a): no placeholder text | Archive with a complete `Config/Local.xcconfig`. [README.md](README.md) has a check for the finished file |
| 5 | The website is not live, and it says that the app cannot be downloaded | `website/settings.txt` has no domain yet, and the pages say this until `APP_STORE_LINK` is filled in | 1.5, 2.1(a), 5.1.1(i) | POOP-013. Follow [the website guide](../../website/README.md) |
| 6 | A reviewer cannot test friends alone | Friends need two accounts, and an invite ends after 48 hours | 2.1(a): full access for the reviewer | The test friend in [app-store.md](app-store.md) solves this without a code change |

## Likely

| | Problem | Evidence | Guideline | Fix |
|---|---|---|---|---|
| 7 | **Fixed, with draft words:** the app never reminded people to ask a doctor before a medical decision | Home and Settings now say "PoopPal is a tracker. It does not give medical advice. Talk to a doctor before you make a medical decision." (`HomeView.doctorReminder`) | 1.4.1: "Apps should remind users to check with a doctor" | The doctor approves or changes the words |
| 8 | An individual may not be allowed to submit this app | The app stores health data | 5.1.1(ix): apps that "require sensitive user information should be submitted by a legal entity" | Decide between a company and an individual account before you pay Apple. See [README.md](README.md) |
| 9 | **Fixed:** nothing filtered names | The database refuses offensive names, so no app can get around it (`private.is_polite` in the first migration). The list is short and in English. `privacy.mjs` tests disguised words, and real names that must pass | 1.2: "a method for filtering objectionable material" | Add words when reports show that some are missing |
| 10 | **Fixed in the app:** it showed no way to contact us | **Support** is now in Settings, next to the privacy policy. It opens the support page, which has our email address | 1.2: "published contact information", 1.5 | The same as for risk 1 |
| 11 | **Fixed:** backup used Apple's iCloud picture, but the backup is not in iCloud | The account card in `AccountSection.swift` now shows the capybara. No iCloud symbol is left in the app | 5.1.3(ii) forbids health data in iCloud | Done in POOP-017 |
| 12 | **Fixed, with draft words:** the consent screen did not list everything | `PrivacyPoints` now lists every kind of data on the server and names Supabase, Apple, and Google. It says that another company delivers our emails, but not which one, because the owner has not chosen it yet. `privacy.mjs` compares the screen with each column of the database, and fails if new data has no words there | 5.1.1(ii), 5.1.2(i): "clearly disclose where personal data will be shared with third parties" | The lawyer reads the new text. Put the name of the email service into the policy and `PrivacyPoints.swift` before you turn on email sign-in |
| 23 | The privacy policy does not promise equal protection by other companies | `website/public/privacy/index.html`, "Companies that help us run", names Supabase, Apple, Google, our email service, and Cloudflare, but not how well they must protect the data | 5.1.1(i): the policy must "confirm that any third party" gives "the same or equal protection" | Ask the lawyer for this sentence, question 37 in [legal-review.md](legal-review.md) |

## Possible

| | Problem | Evidence | Guideline | Fix |
|---|---|---|---|---|
| 13 | A notification can still reveal the topic | The text is neutral, but iOS shows the app's name and icon next to it. "PoopPal" on a lock screen says enough | 4.5.4: no "sensitive personal or confidential information" | Notifications are optional, which helps. Test 3 in [testing.md](testing.md) checks what a stranger can see |
| 14 | The app asks for a name after a sign-in with Apple or Google | `NameForm` in `SignInView.swift`. Apple sends the name only the first time, so a returning person can see an empty field. Google sends it each time. An email account has no name to suggest | 5.1.1(iii), (x) | The reviewer notes explain it. The name is needed for friends only, so the app could ask later |
| 15 | The app could count as a medical app | Messages about symptoms. They only say what a named source says, but some limits are our judgment | 1.4.1 | Signed doctor review, sources in the app (done), and the lawyer's device answer |
| 16 | **Fixed where a law asks for it:** the age question proves nothing | `AdultGate.swift`: "No" and then "Go back" lets anyone choose "Yes". `AgeCheck.swift` now asks Apple for the age range in the places that Apple reports, such as Texas. Nobody under 18 gets in there | 2.3.6, and [local law](https://developer.apple.com/support/age-assurance/) | Archive with Xcode 26.2 or later. The check for the finished file in [README.md](README.md) fails without it. Test 8 in [testing.md](testing.md) |
| 17 | **Fixed:** the day of the last "Not yet" could reach iCloud backup | It is now in the log's folder, which iOS does not back up (`EntryStore.setNotYet`). A day from an older version moves there. The 18+ answer and the notification choice are still in user defaults, and they say nothing about health | 5.1.3(ii) | Test 7 in [testing.md](testing.md) covers the folder on a real iPhone |
| 18 | Reports have no reader | Reports wait in a database table, and nothing alerts the team | 1.2: "timely responses to concerns" | Name a person and a response time. Set a daily reminder, or send an email for each report |
| 19 | **Partly fixed:** a person could remove reports about them | Reports about a deleted account now stay for up to one year after they were made, with the name at that time. Blocks still go, and a new account gets a new ID, so nothing connects it to the old reports | 1.2 | Nothing for the time limit. The owner chose one year |
| 20 | Poop pictures could offend | Drawings only, no photos. Red and black options exist | 1.1, 2.3.8 | Brown only in screenshots |
| 21 | **Fixed:** the version was `0.1.0` | It is now `1.0` (`project.pbxproj`) | 2.2: no betas on the App Store | Done |
| 22 | The app can open on an iPad in iPhone size | `TARGETED_DEVICE_FAMILY = 1`, portrait only | 2.1(a) | Open every screen once on an iPad before you submit |
| 24 | **Fixed in the app, if email sign-in is on:** we could not give the reviewer a login | The app now has an email and password (`EmailSignIn.swift`). The choice is hidden until the owner sets up an email service | 2.1(a): "include demo account info" | Prepare the test account in [app-store.md](app-store.md). Make the video show sign-in and account deletion too |
| 26 | Google sign-in opens a web page | `GoogleSignIn.swift` uses `ASWebAuthenticationSession`, which is a sheet of the iPhone inside the app, and not another browser | 4: a sign-in must not send people to the default browser | Test it with the real Google client on a real iPhone. Test 1 in [testing.md](testing.md) covers it |
| 25 | A reviewer could call the app one more poop app | Other poop trackers exist. The guideline names "fart, and burp apps" as low quality | 4.3(b): no apps "indistinguishable from what's already widely available" | The notes in [app-store.md](app-store.md) say what the app is for and how sharing works |

## What already looks right

- The main features need no account (5.1.1(v)).
- Account deletion is in the app, asks once more, and also cancels the Apple login of an account that has one (5.1.1(v), [Apple's page](https://developer.apple.com/support/offering-account-deletion-in-your-app/)).
- The app offers Google, so 4.8 asks for a login that lets people hide their email. Sign in with Apple does this. It is the first button, and all buttons have the same size.
- The app keeps no token of Google or Apple, on the phone or on the server (5.1.1(v): no "credentials or tokens to social networks off of the device").
- The log folder stays out of iCloud backup (5.1.3(ii)). Test this on a real iPhone.
- There are ways to report and block a person (1.2).
- Notifications are optional, and the app explains them before iOS asks (4.5.4).
- No ads, analytics, or tracking, so no tracking question is needed (5.1.2).
- The app asks for no camera, photos, contacts, or location, so it needs no purpose texts.
- Each health message links to its source.

## Fixed in this change

- Added the missing privacy manifest. Without its user defaults reason, App Store Connect refuses the upload.
- Added the encryption key, so each upload skips that question.
