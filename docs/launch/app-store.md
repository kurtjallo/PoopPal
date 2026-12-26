# App Store submission

Draft from December 24, 2026. The screens, the notes for the reviewer, and the App Privacy answers were compared with the redesigned app on December 25. The answers come from the app's code, not from the privacy policy. Apple's pages change, so open each link again before you submit.

**OWNER** marks a choice for the owner. **LAWYER** marks a choice that a lawyer should confirm. Replace every `[[PLACEHOLDER]]`.

## Listing

[Name and subtitle limits](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/), [other limits](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information/). `docs/launch/check-listing.sh` counts every text below and fails if one is too long.

### Name (30 characters at most)

<!-- limit 30 characters -->
```text
PoopPal
```

Risk 3 in [app-review-risks.md](app-review-risks.md) names four apps with the same main name.

### Subtitle (30 characters at most)

<!-- limit 30 characters -->
```text
Your private poop log
```

### Promotional text (170 characters at most)

<!-- limit 170 characters -->
```text
Log a poop in a few taps and see your own patterns. No account needed. Add a friend only if you want to, and choose exactly what they see.
```

### Keywords (100 bytes at most)

<!-- limit 100 bytes -->
```text
stool,tracker,bowel,bathroom,diary,toilet,habit,digestion,gut,journal,calendar,symptom,movement
```

These repeat no word from the subtitle, and they name no other app, company, or disease. "Bristol" is missing on purpose. See the copyright question in [legal-review.md](legal-review.md).

### Description (4,000 characters at most)

<!-- limit 4000 characters -->
```text
PoopPal is a private poop log.

LOG IN A FEW TAPS
Choose a shape, a size, and a color from simple pictures. Add symptoms, or that you are on your period, if you want to. You can also save symptoms without a poop, change a log, or add one for an earlier day.

SEE YOUR OWN PATTERNS
Look back at your calendar. After enough logs, see how often you usually go, and your most common shapes, sizes, and colors.

READ WHAT TRUSTED SOURCES SAY
For some logs, the app shows what a public health source says, with a link to its page. The app is a tracker and gives no medical advice. It never says that you are healthy or sick, and it can miss things. It does not replace a doctor. Always ask a doctor before you make a medical decision. In an emergency, call your local emergency number.

PRIVATE BY DEFAULT
You do not need an account. Without one, your log stays on your iPhone. There are no ads and no tracking.

SHARE ONLY IF YOU WANT TO
With an account, you can back up your log and add friends with a private link. You choose what each friend sees: nothing, yes or no, times, or times and details. Friends never see your symptoms or your period. You can pause sharing, or remove, block, or report a friend at any time.

YOUR DATA IS YOURS
Export your whole log as a spreadsheet file. Delete your account and its server data in the app.

If you create an account, your log is stored on our server. It is not end-to-end encrypted, so our team and our hosting company could technically read it. If you do not want that, use the app without an account.

For people who are 13 or over. Health information, accounts, and friends are for people who are 18 or over.
```

If the release has no accounts, remove every line about accounts, backup, and friends. Guideline 2.3.1 forbids text about features that the app does not offer.

### Other fields

| Field | Value | Who decides |
|---|---|---|
| Primary category | Health & Fitness | OWNER |
| Secondary category | Lifestyle | OWNER |
| Support URL | `https://[[DOMAIN]]/support/` | Needs POOP-013 |
| Marketing URL (optional) | `https://[[DOMAIN]]/` | OWNER |
| Privacy policy URL | `https://[[DOMAIN]]/privacy/` | Needs POOP-013 and LAWYER |
| Copyright | `[[YEAR]] [[LEGAL_NAME]]` | OWNER |
| Price | Free. The app has no purchases | OWNER |
| Version | `1.0`, the same as `MARKETING_VERSION` in the project | OWNER |
| Content rights | LAWYER, because of the Bristol chart question. The title font, Baloo 2, has an open license (`PoopPal/Design/Fonts/Baloo2-OFL.txt`) | LAWYER |
| License agreement | Apple's standard one, unless the lawyer wants another | LAWYER |
| Countries | See [legal-review.md](legal-review.md) | OWNER and LAWYER |
| What's New | Not used for a first version | |

Why not Medical: the app is a log, and that category invites the closer look of guideline 1.4.1. Health & Fitness still brings the medical device question below.

## App Privacy answers

[Apple's definitions](https://developer.apple.com/app-store/app-privacy-details/). "Collect" means to send data off the phone and keep it longer than one request needs. Data that people send only if they create an account still counts.

First answer: **Yes, we collect data from this app.** For every type below, the answers are the same:

- **Used for:** App Functionality only
- **Linked to the user:** Yes
- **Used for tracking:** No

| Type in App Store Connect | What it is here | Proof in the code |
|---|---|---|
| Contact Info: Name | The name that Apple or Google suggests, or the one you type. With Google, Supabase Auth also saves the name on the Google Account | `AppleSignIn.swift`, `GoogleSignIn.swift`, `SupabaseServer.saveProfile` |
| Contact Info: Email Address | The address from Apple, which can be a hidden one, from Google, or the one you type | `AppleSignIn.swift`, `GoogleSignIn.swift`, `EmailSignIn.swift`. Supabase Auth saves it with the account, and in its login history |
| Health & Fitness: Health | Every log, with symptoms and whether you were on your period | `ServerEntry` in `SupabaseServer.swift`, table `entries` |
| Contacts: Contacts | Who your friends are, who you block, and who you report. Apple's definition includes a "social graph". The app never reads the address book | Tables `friend_links`, `blocks`, `reports` |
| User Content: Other User Content | The text of a report about a friend. Apple names this type for "generic free form text fields" | `ReportView.swift`, table `reports` |
| Identifiers: User ID | The account ID, and the ID of Apple or Google for the person | `profiles.id`. Supabase Auth saves the other IDs |
| Identifiers: Device ID | The notification address of the phone. Also the IP address that Supabase Auth saves with each login and in its login history, and that Cloudflare gets for the check for robots | `Notifications.swift`, table `push_tokens`, `RobotCheck.swift`. [Supabase session model](https://github.com/supabase/auth/blob/master/internal/models/sessions.go) |
| Other Data: Other Data Types | The time zone, and the settings for sharing. Also when each login started and was last used, and the name and version of the app and the system that it came from. With an email and password, also the technical details that Cloudflare reads to find robots | `Account.updateTimeZone`, tables `profiles` and `friend_links`. The same session model. `RobotCheck.swift` |

Do **not** select these, because the app does not ask for them and has no code that measures how people use it: Fitness, Location, Photos or Videos, Audio Data, Emails or Text Messages, Customer Support, Browsing or Search History, Purchases, Usage Data, Diagnostics, Sensitive Info. Decisions 1, 2, and 4 below say where a stricter reading is possible.

Six answers need a decision:

1. **LAWYER: IP address.** Apple says to choose a type by how you use it. Supabase uses it for login security, so this draft puts it under Device ID. Nobody uses it as a location.
2. **LAWYER: Time zone.** `America/Toronto` hints at a region. This draft uses Other Data Types. The stricter answer is Coarse Location.
3. **LAWYER: Sensitive Info.** Apple's examples include pregnancy and disability, which the app never asks about. This draft treats all logs as Health only.
4. **LAWYER: Technical logs.** Supabase logs each request with its time, the IP address, and often the account ID, so the logs show when a phone used the server. [Supabase's page about logs](https://supabase.com/docs/guides/telemetry/logs) says how long it keeps them. This draft assumes that nobody uses them to study how people use the app, so it counts them with the logins, under Other Data Types. The stricter answer is Usage Data: Other Usage Data, for App Functionality.
5. **LAWYER: Google's profile picture.** Google's login also gives Supabase a link to the person's picture. The app never loads or shows it. This draft counts the link with Name. The stricter answer is Other User Contact Info.
6. **LAWYER: Cloudflare's check for robots.** It runs only for people who use an email and password. [Cloudflare's notice](https://www.cloudflare.com/turnstile-privacy-policy/) lists the IP address, the browser name, and features of the connection (a TLS fingerprint). It says that they do not identify a person, and that Cloudflare also uses them to improve the check. Apple counts security under App Functionality, so this draft adds no new type. Nothing is used for ads, so it is not tracking.

A password is not a type in Apple's list. Supabase keeps only a hash of it.

If one answer changes, change `PoopPal/PrivacyInfo.xcprivacy` too.

## Privacy manifest

`PoopPal/PrivacyInfo.xcprivacy` holds the same answers in the form that Xcode reads ([Apple's guide](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)). It also names one [required reason API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api):

| Entry | Why | Proof |
|---|---|---|
| User defaults, reason `CA92.1` (data that only this app can read) | The age group ("18 or over" or "13 to 17"), what Apple said last about the age, the notification choice, how you signed in last, if a sign-in did not finish, and which account you asked to delete, until the server confirms it | `@AppStorage` in `AgeGate.swift`, `UserDefaults` in `Notifications.swift` and `Account.swift` |

How this was checked on December 25, 2026, after the redesign, with a Release build for iPhone. Repeat it when a package or the storage code changes:

- The built `PoopPal.app` contains `PrivacyInfo.xcprivacy`, and it equals the source file.
- `nm -u` on the built program lists user defaults, but no file date, disk space, or start time function from Apple's list. No text for the keyboard list, a file date, or `systemUptime` is in the program.
- `supabase-swift` 2.56.0 has no manifest of its own. It is compiled into the app, so its code counts as the app's code. It calls `attributesOfItem` once, for a file size, which is not on Apple's list.
- The check for robots adds no package. Cloudflare's script runs inside a web view (`RobotCheck.swift`), so its code is not part of the app, and it needs no entry for a required reason API. What it collects is in the answers above.
- `supabase-swift` sends its version, the system name, and the iOS version with each request (`X-Client-Info`). It holds no analytics code. `swift-crypto` brings its own manifest, which declares nothing. The other five packages have no manifest, and their code uses nothing on Apple's list.

## Encryption

`Config/Info.plist` now says `ITSAppUsesNonExemptEncryption = false`, so App Store Connect does not ask at each upload. [Apple's rule](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations): use `NO` if the app only uses exempt encryption, such as HTTPS from the system.

Proof: the app uses HTTPS through `URLSession`, and SHA-256 from Apple's CryptoKit for the login. The built program links Apple's `CryptoKit` and `Security`, and holds no BoringSSL code from `swift-crypto`.

**OWNER:** Apple says that the owner is responsible for this answer, and that exempt apps may still owe the US government a yearly report. Apple also lists extra rules for France. See [Apple's overview](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance).

## Age rating

[Definitions](https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/), [how to answer](https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/).

| Question | Answer | Why |
|---|---|---|
| Parental Controls | No | The app has none |
| Age Assurance | Yes | Where a law asks for it, the app checks the age with Apple's Declared Age Range API (`AgeCheck.swift`). Elsewhere it only asks "How old are you?" |
| Unrestricted Web Access | No | Links open in Safari |
| User-Generated Content | No. **OWNER** | Apple means "broad distribution". Here, only accepted friends see a name and poop times |
| Social Media | No | No feed |
| Messaging and Chat | No | Friends cannot write to each other |
| Shared Location | No | |
| Advertising | No | |
| Profanity or Crude Humor | Infrequent. **OWNER** | Apple's examples include "jokes about bodily functions". The app tells no jokes, but it has a cheerful capybara character |
| Horror, Alcohol, Tobacco, or Drugs | None | |
| Dating and Relationships | No | |
| Medical or Treatment Information | Infrequent. **LAWYER** | Some logs show "Get emergency help now", or what a health source says about when to contact a doctor. "Frequent" gives 16+ |
| Health or Wellness Topics | Yes | Information from public health sources about poop and symptoms |
| Sexuality, Nudity, Violence, Weapons | None | |
| Gambling, Contests, Loot Boxes | None | |

By Apple's table, these answers give **13+**. That is also the lowest age that the app accepts, so do not choose a higher one.

The age rating does **not** replace the age checks in the code that some laws require ([Apple's answer](https://developer.apple.com/support/age-assurance/)). The app has that check. It sends no age anywhere, so the App Privacy answers do not change.

## Regulated medical device

[Apple's page](https://developer.apple.com/help/app-store-connect/manage-app-information/declare-regulated-medical-device-status/). The question appears for Health & Fitness apps in the US, UK, EU, and EEA.

**LAWYER.** The draft answer is **No**. As a fact, nobody has cleared, registered, or marked this app as a device. That does not settle whether it should be one, because it shows what health sources say about medical care, based on the symptoms that people log. Do not save an answer before the lawyer has read [legal-review.md](legal-review.md).

## Notes for the reviewer (4,000 bytes at most)

Set **Sign-in required** to off, because the main features work without an account. Fill in the contact fields too. Then paste this:

<!-- limit 4000 bytes -->
```text
WHAT THE APP IS
A private poop log for people who are 13 or over. People log for themselves and see their own patterns. Adults can also read what health sources say, back up the log, and choose what each friend sees. From 13 to 17, the log stays on the phone, and there are no friends and no health messages. No purchases, no ads, no tracking, no AI. The main features need no account.

START
1. Tap "18 or over". Where a law asks for it, iOS then shares the age range.
2. On the Home tab, tap "Yes, log it!". Choose a shape, a size, and a color. Then tap "Done".
3. The Tracker tab has a calendar. To add older logs, choose a day and tap "Add a poop". The card below the calendar shows your usual rhythm after 10 poops on at least 4 days. Tap the card to see the charts.

HEALTH MESSAGES
Fixed rules on the phone decide when to show a message. It says what a public source says, and links to it (NIDDK, MedlinePlus, or Cleveland Clinic). To see one: on Home, tap "Log symptoms only", choose "High fever", and tap "Save check-in". Home then shows the message for 48 hours, or until you delete the check-in in Tracker. The app does not diagnose, measure, or treat anything, and does not use HealthKit. Logs are kept out of iCloud backup.

ACCOUNT
Accounts are optional. You can use this test account: Settings > "Back up your log" > "Continue with email" > "I already have an account".
Email: [[REVIEW_EMAIL]]
Password: [[REVIEW_PASSWORD]]
You can also continue with Apple or Google. A new account then asks for the name that friends will see. Apple or Google can suggest it, and you can change it.

FRIENDS (one iPhone is enough)
We run a test friend named "[[TEST_FRIEND_NAME]]", who logs every day during the review. After you sign in, open one of these links on the iPhone, tap "Add friend", and then tap "Done". Each link works once:
[[REVIEW_LINK_1]]
[[REVIEW_LINK_2]]
[[REVIEW_LINK_3]]
The test friend then appears on the Friends tab. Tap the friend to choose what you share.

REPORT AND BLOCK
Friends > tap the friend > "Report" or "Block". A block ends the friendship at once. To undo it: Settings > "Blocked people" > tap the name > "Unblock". To be friends again, use another link from above. Our team reads reports within [[REPORT_HOURS]] hours. Friends cannot send messages, photos, or posts. They see only a name and what each person chose to share. There is no public search or profile.

NOTIFICATIONS
Optional. After you add the test friend, tap "Turn on notifications" on the Friends tab. To change it later: Settings > "Friend updates". A notification says only "You have an update from" and the name.

DELETE THE ACCOUNT
Settings > "Delete account". On the next screen, tap "Delete account" again, and confirm. This deletes all server data, except reports about the person. If the account uses Apple, Apple asks you to sign in, and the app also cancels the Apple login. If you delete the test account, make a new one with Apple, Google, or your own email. The app then asks whether to delete the log on the phone too.

CONTACT DURING REVIEW
[[CONTACT_NAME]], [[CONTACT_PHONE]], [[CONTACT_EMAIL]]

VIDEO OF SIGN-IN, FRIENDS ON TWO IPHONES, AND ACCOUNT DELETION
[[VIDEO_LINK]]
```

### Prepare the test account

The reviewer cannot read our email, so the account must exist and be confirmed before you submit. Email sign-in must be on in the build that you submit. If it is off, take the test account out of the notes, and say that the reviewer needs their own Apple Account.

1. On an iPhone, create an account with **Continue with email**. Use an address that you can read, and a password that you use nowhere else.
2. Type the code, choose a made-up name, and log a few brown poops. Then sign out, and delete the log on the phone.
3. Put the email and the password into the notes in App Store Connect only. This repository is public.
4. Sign in with it once more on the day you submit. Reviewers can delete the account, so check it again after each review.

### Prepare the test friend

A normal invite ends after 48 hours, and a review can take longer. This needs no change in the app:

1. Sign in on a second iPhone with an account that holds no real log. Use a made-up name.
2. Create one invite for each link in the notes. Send each link to yourself. The app allows 10 open invites.
3. In the Supabase dashboard, open **SQL Editor** and run this with the test account's ID. It extends only that account's open invites:

	```sql
	update public.invites set expires_at = now() + interval '30 days'
	where inviter_id = '<test-account-id>' and accepted_at is null;
	```

4. Do not create another invite before you run step 3, and do not use the links yourself.
5. Log a brown poop on the test phone every day until the review ends. Set the level for each reviewer to **Times and details**.
6. After the review, remove the reviewers as friends.

## Screenshots

[Sizes](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/): one set for the 6.9-inch iPhone, 1320 × 2868 pixels, portrait. Apple scales it for smaller phones. You can upload 1 to 10.

| | Screen | Caption |
|---|---|---|
| 1 | Home, with 2 logs | Log in a few taps |
| 2 | The shape question | Simple pictures, no typing |
| 3 | Tracker, with a filled month | Look back at any day |
| 4 | Tracker > the rhythm card, with 30 or more logs | See your own patterns |
| 5 | Friends > a friend, with the four levels | Choose what each friend sees |
| 6 | Settings > Privacy | Private by default |

- Use the simulator "iPhone 17 Pro Max", light mode, and the time 9:41.
- Use invented data and names (2.3.9). Use brown only. Guideline 2.3.8 asks for pictures that suit all ages.
- Show no health warning. A picture of one can look like a medical claim.
- Shot 5 needs a build with a server. Take each shot again after a change to its screen.
