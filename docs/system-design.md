# System design: private poop tracker for friends

Status: draft for review, December 24, 2026. The app is called PoopPal.

## Goal

You log a poop in a few taps. You see your own patterns. Friends you choose can see how many times you pooped today, and when.

Two rules shape every part of the design:

1. **Friends never read your log.** They get a small answer, such as "twice today, at 8:10 AM and 2:30 PM".
2. **The app never says you are healthy or sick.** It shows patterns, and what trusted health sources say. It gives no advice of its own.

## What a log contains

| Field | Choices |
|---|---|
| Shape | Types 1 to 7, listed below |
| Size | Small, medium, or large |
| Color | Brown, green, yellow, red, black, or pale |
| Time | Now by default, and you can change it |
| Symptoms | Optional taps, such as straining, pain, or visible blood |
| On my period | A switch on the last screen of a log. Off by default |

The shape choices follow the Bristol Stool Chart:

| Type | Name in the app | Looks like |
|---|---|---|
| 1 | Pebbles | Separate hard lumps |
| 2 | Lumpy log | Sausage shape, hard and lumpy |
| 3 | Cracked log | Sausage shape with surface cracks |
| 4 | Smooth snake | Smooth and soft |
| 5 | Soft blobs | Soft pieces with clear edges |
| 6 | Mushy | Fluffy pieces with ragged edges |
| 7 | Liquid | Watery, with no solid pieces |

Size is not part of the medical chart. The app shows it in your history and never uses it for a health warning.

You can also save a **check-in**, which has symptoms but no poop. A constipated person has no poop to log, but the app still needs to know about vomiting or severe pain.

## Main parts

| Part | Choice | Job |
|---|---|---|
| iPhone app | Swift with SwiftUI | Screens, reminders, and health rules |
| Phone storage | SwiftData, with its iCloud sync off | Holds the full log and works offline |
| Server | Supabase, which provides Postgres and login | Backs up logs and answers friends' requests |
| Login | Apple, Google, or an email and password | Gives the user an account. Supabase checks each login |
| Email service | Any service with SMTP. The owner chooses it | Sends the codes for an email account |
| Check for robots | Cloudflare Turnstile | Runs before each email, so false sign-ups cannot use up the emails |
| Website | A few static pages on Cloudflare Pages | Invite links, privacy policy, and support |

Why not Apple's CloudKit: it stores data in iCloud. App Review Guideline 5.1.3 says that apps "may not store personal health information in iCloud".

Why Swift and not Flutter: Flutter's main benefit is one codebase for iPhone and Android, and Android is not planned. Swift gives direct access to iPhone features such as widgets, notifications, and backup settings. If Android becomes a goal later, the Android app is a separate build, but the server stays the same.

## Hosting

| Part | Where it lives |
|---|---|
| iPhone app | On each user's phone, delivered through the App Store |
| Database, login, and server functions | Supabase |
| Website | Cloudflare Pages, on the app's own domain |

The app has no frontend server. The App Store delivers the app and its updates.

The website exists because an invite link needs a web address that opens the app, or the App Store if the app is missing. App Store Connect also asks for a privacy policy link and a support link.

## How one log moves

Example: Alex logs a medium type 4 brown poop at 8:10.

1. The app saves the log on Alex's phone. Weak bathroom signal cannot lose it.
2. The health rules run on the phone. They find nothing to report.
3. If Alex has an account, the app uploads the log. The phone made the log's ID, so a repeated upload cannot create a duplicate.
4. Bo opens the app. The app calls `friends_today()` on the server.
5. The server checks what Alex shares with Bo. Bo sees "Alex pooped once today, at 8:10 AM".

If Alex has not logged anything, Bo sees "Nothing logged yet". The app does not claim that Alex did not poop.

"Today" means the current day in Alex's time zone. Bo's phone shows the times in Bo's time zone.

## Accounts

You can track without an account. Apple requires this when the main feature does not need one, and its rules do not count inviting friends as a main feature.

You need an account to add a friend or to back up your log. Before the first upload, one screen says what the app will store and asks for consent. It names every kind of data, Supabase, Apple, Google, and Cloudflare. The privacy checks compare that screen with the database.

There are three ways to sign in. Everything after the sign-in is the same for all of them.

- **Apple** uses Apple's own sheet. App Review rule 4.8 asks for it because the app also offers Google.
- **Google** opens in the secure sign-in window of the iPhone, without Google's kit. The app checks that the answer belongs to this sign-in, passes Google's signed token to Supabase, and keeps no Google token.
- **Email and password** use a 10-digit code that the person types. It works for 15 minutes. A new account works only after the code. A stranger can sign up with your email first, but the database forgets their password in the same step in which the code proves that the email is yours. The app then saves your password. If the connection is lost in between, the account has no password, and **Forgot password** sets one.

Before each call that can send an email, and before a sign-in with a password, the app gets a token from **Cloudflare Turnstile**, a check for robots. The server refuses the call without it. `RobotCheck.swift` runs the check in a small web view that keeps nothing afterward. Most people see nothing. If Cloudflare is not sure, a box to tap appears. A token works once, so each call gets a new one, and the app stops waiting after 30 seconds, or 2 minutes with the box. Apple and Google need no check. [The server guide](../supabase/README.md#how-the-emails-are-protected) lists the calls and one gap that is left.

A build without a Google client ID, or without `EMAIL_SIGN_IN` and the key of the check, hides that choice. The app does not say whether an email already has an account. The server hides it from a normal sign-up, but not from someone who talks to it directly: it gives other answers, or answers at another speed. Supabase has no setting for this.

Supabase joins logins with the same confirmed email into one account. So the database refuses to change the email of an account. Otherwise, a stranger could move their own account to your email, and your first Google login would open it. A hidden email from Apple is different, so that person gets a second, empty account with Google. To prevent this, the phone remembers the kind of the last sign-in, and the app shows it on the sign-in page and before it offers to delete a log.

A sign-in can stop halfway, for example if the app closes after the code for a forgotten password. The phone notes when a sign-in starts and finishes, and the next start drops a login that did not finish.

You choose the name that friends see, and you can change it in Settings. Friends see the new name the next time their list loads. The database refuses a short list of offensive words, also in disguise. Real names such as Scunthorpe pass. The app cannot know the list, so it says when the server refuses a name.

A log belongs to one account from its first upload. Signing out does not change this, and only that account can receive the log. If someone else signs in, they must first delete the log on the phone, or stay signed out. Deleting the account frees the log, so it can join a new account. If the answer to a deletion got lost and the login then ended, the app cannot prove the deletion, so it asks whose log it is first.

### Login tokens

The app has no token code of its own. Supabase makes, checks, renews, and ends every token.

- **Made:** after any of the three sign-ins, the login service gives the phone two tokens. The access token (a JWT) says who you are, works for 1 hour, and is signed with a key that only the server has. The refresh token gets the next pair. Both are only in the Keychain of the iPhone.
- **Checked:** the web API checks the signature and the end time of each access token. Only then do the row rules use the person's ID in it (`auth.uid()`). The two functions also ask the login service if the login still exists. They take the person from the token, and never from the request.
- **Renewed:** the app gets a new pair before the old access token ends. Each refresh token works once. If the answer gets lost, the phone gets the same new pair again. If someone uses an older token again after 10 seconds, the server ends that whole login.
- **Ended:** signing out ends the login on that phone. A new password ends the logins on all other phones. A login that is older than 24 hours cannot set a password without a new code, so a stolen access token is not enough. Deleting the account ends all of them.

One limit: the web API does not ask if a login still exists. So an access token that was already given out can still read and change that person's rows until it expires, at most 1 hour after a sign-out or a new password. The refresh token and both functions stop at once. After the account is deleted, there are no rows left, and the database refuses new ones.

[The attack tests](../supabase/tests/attacks.mjs) try forged, stolen, and old tokens against the real services.

### Without an account

Without an account, the log exists only on the phone. If you lose the phone, you lose the log. The app must say this clearly.

## Sharing

Alex picks one level for each friend. Alex and Bo can choose different levels for each other.

| Level | What the friend sees |
|---|---|
| Off | Nothing |
| Yes or no | Pooped today, or nothing logged yet |
| Times (default) | How many times today, the time of each, and the last time if there are none today |
| Details | The above, plus the shape, size, and color of each poop today |

Symptoms, periods, and health warnings are never shared in version 1. One switch pauses all sharing. A friend cannot tell "paused" from "off".

To add a friend, you send a private link. It works once and expires after 48 hours. There is no public search. You can remove, block, or report a friend.

## Data

[The migrations](../supabase/migrations/) hold the full database. The real project already has the first one, so every change needs a new file. [The server guide](../supabase/README.md) lists the setup steps.

| Table | Holds | Who can read it |
|---|---|---|
| `profiles` | Name, time zone, pause switch | The owner |
| `entries` | Poops and check-ins | The owner |
| `deleted_entries` | The IDs of deleted entries, and nothing else | The owner |
| `friend_links` | One row per direction, with a sharing level | The person sharing |
| `invites` | A scrambled copy (hash) of each invite code | Nobody directly |
| `blocks` | Who blocked whom | The person who blocked |
| `reports` | Reports about users | The app team only |
| `push_tokens` | The notification address of each phone | Nobody directly |

`friends_today()` is the only path to friend data. One path means one place to check for privacy mistakes. It also returns the level you share with each friend, so it doubles as your friend list. It returns the 100 newest poops of a day at most, so nobody can fill a friend's phone.

The server follows these rules:

- **Deleted entries stay deleted.** Deleting saves the entry's ID. If an old upload arrives later with that ID, the server ignores it.
- **An entry ID belongs to one person.** Two people can hold the same ID, so nobody can overwrite or detect another person's entry.
- **The server decides what "today" is.** It uses the time of each poop and the owner's time zone. A wrong `local_day` from a phone changes nothing for friends.
- **A friendship ends completely.** After a removal or a block, the open invite links of both people stop working. Otherwise someone with an older link could come back.
- **Errors give nothing away.** A used, expired, blocked, or wrong invite gives the same error. Blocking or reporting an ID with no account looks like success.
- **Limits:** 10 open invites, 10 reports a day, 10 phones, 20,000 entries, and 200,000 deletions for each person, and 200 changed rows in each request. A login carries 10,000 bytes of extra data at most. So one account cannot fill the disk or slow down the friend list of someone else.

Notifications work in two steps, so a failed one cannot affect a saved log:

1. The first upload of a poop from the last hour adds a note on the server. An edit or a retry does not.
2. The app calls `notify-friends`. The server removes the note, checks each friend's level, and sends at most one notification in 5 minutes.

A friend with the "Yes or no" level gets a notification only for the first poop of the day. More would reveal the count.

[The privacy checks](../supabase/tests/privacy.mjs) run the migration in a real Postgres engine and try to break the rules. For example, a friend tries to raise their own access.

## Health rules

The rules are one table in the app code. Each row has a condition, an urgency, and one or more messages. A message has two parts: what the person logged, and then what one named source says, with a link to that page. The app adds no advice of its own. The one exception is the emergency row, which also says to call the local emergency number. The rules run on the phone, and the app does not store or upload the warnings.

| Condition | Message level | Source |
|---|---|---|
| Possible blood, plus faint or confused in the last 48 hours | Get emergency help | [Bleeding][bleeding] |
| A blood sign in the last 7 days | Important health information | [Bleeding][bleeding] |
| A type 6 or 7 log, plus high fever, severe pain, vomiting, dehydration, faint, or confused, both in the last 48 hours | Important health information | [Diarrhea][diarrhea] |
| Six or more type 6 or 7 logs in 24 hours | Important health information | [Diarrhea][diarrhea] |
| Types 6 or 7 on 3 days in a row | Important health information | [Diarrhea][diarrhea] |
| Constipation pattern, plus severe pain, vomiting, fever, blood, lower back pain, weight loss, or no gas in the last 7 days | Important health information | [Constipation][constipation] |
| Severe pain, no gas, faint, confused, dehydration, or high fever in the last 48 hours, with or without a poop | Important health information | The MedlinePlus page of each symptom |
| Color other than brown for more than 3 days | Health information | [Color][color] |
| Vomiting or weight loss without trying in the last 48 hours, with or without a poop | Health information | The MedlinePlus page of each symptom |
| Constipation pattern alone | Health information | [Constipation][constipation] |

[bleeding]: https://www.niddk.nih.gov/health-information/digestive-diseases/gastrointestinal-bleeding/symptoms-causes
[diarrhea]: https://www.niddk.nih.gov/health-information/digestive-diseases/diarrhea/symptoms-causes
[constipation]: https://www.niddk.nih.gov/health-information/digestive-diseases/constipation/symptoms-causes
[color]: https://my.clevelandclinic.org/health/symptoms/stool-poop-color

The rows belong to five topics: bleeding, diarrhea, constipation, color, and symptoms. Each topic shows only its most urgent message, so one bad day does not repeat the same information.

The **symptoms** topic is the two rows that say "with or without a poop". It exists for people who have symptoms but no poop to log. Its card has one message for each symptom that was logged. Only the emergency message hides it, because the page about a symptom can say more than the page about the poop. For example, a loose poop with confusion shows the diarrhea message, and also that sudden confusion is a reason to call the emergency number.

A **blood sign** means visible blood, a tarry poop, or a red or black color with the answer "I don't know". **Possible blood** also includes a red or black color that has no answer yet, because an emergency must not wait for a question.

A **constipation pattern** means either of these:

- Most poops in the last 7 days are type 1 or 2. The message about constipation alone needs at least two such poops, so a single hard poop does not show it. A serious symptom needs only one.
- There are fewer than 3 poops in the last 7 days, and the user confirms that no logs are missing. The app asks only when the history goes back at least 7 days.

The limits are exact:

- Six logs count when the first and the last are 24 hours apart or less. The message stays for 48 hours after the last one.
- For 3 days in a row, the third day is today or yesterday.
- For color, the logs without a brown poop between them cover at least 4 calendar days. A gap of more than 3 days starts a new count. A color that food or medicine explains is skipped.

Red and black trigger a follow-up question first, because beets, iron pills, and Pepto-Bismol can cause them. The question replaces the warning until the user answers it. An "I don't know" answer counts as a possible warning. The app saves it as `unknown`, not as a symptom and not as a harmless cause. If the user changes the color, the old answer is removed.

The app asks once how old the person is. Under 13, it does not open. From 13 to 17, it works as a build without a server: the log stays on the phone, and there are no friends. One card that says to tell an adult replaces the health messages, because their sources describe adults. Where Apple says that a law asks for it, `AgeCheck` also gets the age range from Apple, and the younger answer counts. It stays on the phone. Until Apple confirmed an age, the app checks again at each start. Nothing goes to the server before that check is done (`ServerWork` in `PoopPalApp.swift`).

A doctor must review the conditions and wording before launch. The sources describe adults, so only adults see the messages.

## Screens

The app has four tabs.

1. **Home** is about today.
	- Before your first log of the day, the capybara asks "Did you poop today?" with **Yes, log it!** and **Not yet**. **Not yet** closes the question and says "No rush!". Only the day is saved, next to the log on this phone.
	- After a log, the screen turns blue and shows "2 times today!", each poop with its time, and **Log another**.
	- **Log symptoms only** saves a check-in.
	- A health question or health information comes first. The screen is then plain, without the capybara.
	- The last line always says to talk to a doctor before a medical decision. It is below the buttons, away from the capybara.
2. **Tracker** is about the past: a month calendar, your usual rhythm, and the logs of the chosen day. The calendar shows a poop on each day with a log, and a number if there was more than one. You can add, edit, and delete logs there. The rhythm card opens the charts: how often you go, and your common shapes, sizes, and colors.
3. **Friends** has **Invite a friend** and one card for each friend, with the times and a count such as "2×", or "Nothing logged yet". A card opens what they share with you, and what you share with them.
4. **Settings:** account, name, and backup, pause sharing, blocked people, notifications, export, privacy, privacy policy, support, the doctor reminder, and delete account. The two links to the website show only if the build has its address.

The log flow opens over the tabs. It asks for shape, size, and color, one question at a time. Symptoms are optional.

The last screen has the switch **On my period**. Many people poop differently then: in [a study of 156 healthy women](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3901893/), 73% had a gut symptom before or during their period. Two rules apply:

- **It never changes a health message.** A period does not explain blood in a poop, so a red poop gets the same question and the same warning. The health rules do not read the switch.
- **It only describes.** After 3 period days and 3 other days with a poop, Patterns shows the average number of poops a day and the most common shape for both, from the last 90 days.

If nothing needs a calm screen, the capybara has a blanket and a hot water bottle instead of confetti.

The usual rhythm is the middle gap between your recent poops. The app shows it after 10 logs.

## Look and feel

[ui-mockup.html](ui-mockup.html) shows the main screens. Duolingo inspired the flow. The colors, drawings, and character are our own.

- Ask one question per screen, with large picture choices and few words.
- Move to the next question on tap. A **Next** button is not needed.
- Each tab has its own strong color at the top. It is the same in light and dark mode. Below it, dark mode uses warm, dark browns.
- Home and Friends show the capybara in a tiled bathroom. The tiles and the floor are drawn in the color of the header.
- Buttons and cards are thick, with a solid edge under them. A pressed button moves down onto its edge.
- Use blue for actions, and yellow for progress and the chosen day. Text on a header color is dark brown, never white.
- Titles and big numbers use Baloo 2, the typeface of the logo. All other text uses the rounded system font. `Typography.swift` lists every style.
- Celebrate the log, not how often someone goes. Do not add streaks, leaderboards, or guilt reminders.
- Do not celebrate a log that triggers a health question or warning. Show a calm screen instead, without the capybara. It also stays away when a log with a health answer does not save.
- Next to very large text, the picture shrinks and then goes away before any words are cut off.

## Privacy and safety

- The app has no ads and no advertising or analytics kits from other companies.
- iOS saves a picture of the last screen for the app switcher. `ScreenCover` hides the app before that, so the picture never shows the log.
- The log must stay out of iCloud backup. The app keeps the database and the day of the last **Not yet** in one folder, and marks that folder with `isExcludedFromBackup`. Test this on a real iPhone first.
- **Delete account** removes all server data, except reports about that person. Each of those is deleted one year after it was made. If the account uses Apple, the app asks for a new Apple sign-in at that moment, so it can also cancel (revoke) Apple's login token. Other accounts get one more question. Deletion continues even if that step fails.
- Notifications say "You have an update from Alex". They do not mention poop, because other people can see a lock screen.
- The app never writes a password, a code, or a token of Apple or Google to a log, an error, or a file. Supabase keeps a hash of the password.
- Supabase and the app team could technically read server data. The privacy policy must say so. End-to-end encryption would prevent this, but it makes account recovery much harder, so version 1 does not include it.

## Build order

Each step ends with something you can check.

1. **Solo tracker:** log, history, and phone storage. Check that the database file is excluded from backup.
2. **Health rules and patterns:** test every row of the rules table.
3. **Accounts and backup:** sign in, upload, restore on a second phone, and delete the account.
4. **Friends:** invites, sharing levels, pause, block, and report. Run the privacy checks against the real server.
5. **Notifications and launch checks:** doctor review, lawyer review (including the trademark check), and TestFlight.

Not in version 1: photos, chat, maps, leaderboards, AI analysis, home screen widgets, and Apple Health.

## Open questions

- **Trademark:** can we use "PoopPal" in the launch markets? See the [legal review](launch/legal-review.md).
- **Age laws:** Texas has a law about app store ages, and court cases about it are active. A lawyer must check the current rules before launch.
