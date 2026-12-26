# Tests on real iPhones

The simulator and the automatic checks cannot cover these. Nobody has run these tests yet.

## What you need

- iPhone A and iPhone B, with iOS 18 or later. One of them should run the oldest iOS version you support.
- Two Apple Accounts of your own, with two-factor sign-in. Use no real log.
- A Google Account, and an email address that you can read on the iPhone. Turn on both choices in the server guide first.
- The server from [the server guide](../../supabase/README.md) and the website from [the website guide](../../website/README.md).
- `Config/Local.xcconfig` with all six values: server address, key, `INVITE_DOMAIN`, `GOOGLE_CLIENT_ID`, `EMAIL_SIGN_IN`, and `TURNSTILE_SITE_KEY`.
- Your team in Xcode under **Signing & Capabilities**.

Tests 1 to 4 and 6 work best with a TestFlight build. Test 5 needs a Mac and Xcode.

Write the date, the build number, the iPhone model, the iOS version, and **pass** or **fail** next to each result.

## 1. Back up, and restore on a second phone

| | Do this | Expect |
|---|---|---|
| 1 | A: open the app. Tap **18 or over** | The Home tab, with "Did you poop today?" |
| 2 | A: tap **Yes, log it!**. Choose **Smooth snake**, **Medium**, **Brown**. Tap **Done** | "1 time today!", with the time below |
| 3 | A: tap **Log symptoms only**. Choose **Mild pain**. Tap **Save check-in**, then **Done** | Back on Home. The count is still 1 |
| 4 | A: open **Settings**. Tap **Back up your log** | A screen that says "Nothing is sent until you continue." |
| 5 | A: tap **Continue with Apple**. Choose **Hide My Email**. Confirm | The app asks for your name |
| 6 | A: type a name, and tap **Save name** | Settings shows the name and **Backed up** |
| 7 | B: open the app, answer the age question, then **Settings > Back up your log**, with the **same** Apple Account | No question about the name |
| 8 | B: open **Tracker**, with today chosen | The poop **and** the check-in, with the same times |
| 9 | B: delete the poop in Tracker, with the trash button. A: close the app and open it again | The poop is gone on A too |
| 10 | A: turn on Airplane Mode. Log another poop | It saves at once. Settings says **Waiting for a connection** |
| 11 | A: turn off Airplane Mode, and open the app again | **Backed up**. The poop appears on B after you open the app there |
| 12 | A: open **Settings**, and tap **Privacy policy** and **Support** | Each opens the right page of your website |

Then test the other two ways to sign in, on B. Sign out there first, and delete the log on B.

| | Do this | Expect |
|---|---|---|
| 13 | B: tap **Back up your log** | "You used Apple last time." above three buttons of the same size |
| 14 | B: tap **Continue with Google**, and close Google's window | The same page, with no error |
| 15 | B: tap **Continue with Google** again, and sign in with a Google Account that has another email than A | Google's page names PoopPal, and not a supabase.co address. The app then asks for a name and suggests the one from Google |
| 16 | B: open **Settings > your name** | **Signed in with Google** |
| 17 | B: sign out, and delete the log on B. Tap **Back up your log > Continue with email**. Type your email, and tap the password field | The iPhone suggests a strong password |
| 18 | B: turn on Airplane Mode, and tap **Create account**. Then turn it off, and tap it again | First "There is no connection". Then an email with a 10-digit code and no link. The iPhone offers the code above the keyboard. If "Tap the box to continue" appears, tap the box |
| 19 | B: type a wrong code first, and then the right one | First "This code is wrong or too old". Then the question about the name |
| 20 | B: sign out. Continue with email again, and tap the password field | The iPhone offers the saved password |
| 21 | B: tap **Forgot password**, and choose a new one with the code | You are signed in. The old password no longer works |
| 22 | B: on the page for the new password, close the app after you ask for a code. Open it again | You are signed out, and the old password still works |

## 2. Friends: invite link, with and without the app

Phone B now needs the **second** Apple Account. On B: **Settings > your name > Sign out > Sign out and delete the log here**. Then sign in with the second account.

| | Do this | Expect |
|---|---|---|
| 1 | A: on Friends, tap **Invite a friend**, then **Create a link** | The share sheet opens |
| 2 | A: send the link to B in Messages | A link that starts with your domain |
| 3 | B: tap the link | The app opens and asks "Share with a friend?". Nothing is shared yet |
| 4 | B: tap **Add friend** | "You and … are friends" |
| 5 | B: tap the same link again, then **Add friend** | "This invite does not work" |
| 6 | A: make a new link. B: open it in Safari, and tap **Open in PoopPal** | The app opens and asks again. Tap **Not now** |
| 7 | B: delete the app. Tap the link from step 6 again | The website opens and says how to get the app. It shows no error |
| 8 | B: install the app again, answer the age question, sign in, and tap the link once more | The app opens and asks "Share with a friend?" |
| 9 | A: tap **Settings > your name > Change name**. Type a very rude word, and tap **Save name** | "This name is not allowed". The old name stays |
| 10 | A: type a normal name, and tap **Save name**. B: pull down on Friends | B sees the new name |

If step 3 opens the website while the app is installed, run the check in [the website guide](../../website/README.md#publish), step 8. It also checks Apple's link file. iOS can need some hours after a first deploy.

## 3. A notification from a friend

A and B must be friends.

| | Do this | Expect |
|---|---|---|
| 1 | B: on Friends, tap **Turn on notifications**, then **Allow** | The card disappears |
| 2 | B: lock the phone | |
| 3 | A: log a poop | Within a minute, B shows "You have an update from" and the name. The message has no word about poop |
| 4 | B: look at the whole lock screen, with the app's name and icon | Write down whether a stranger would know the topic |
| 5 | B: tap the notification | The Friends tab opens and shows the new time |
| 6 | A: change the size of that log | B stays silent |
| 7 | A: wait 6 minutes. B: turn off **Settings > Friend updates**, then lock. A: log again | B stays silent |
| 8 | B: turn it on again, then **Settings > your name > Sign out > Sign out and keep the log here**. A: wait 6 minutes and log again | B stays silent |

A build from Xcode and a TestFlight build use different Apple services. Run steps 1 to 5 with both.

## 4. Delete an account

Do this last. It deletes the account of phone A.

Test 3 ends with B signed out. First sign in again on B, and check that A is in the list of friends. Without this, step 7 proves nothing.

| | Do this | Expect |
|---|---|---|
| 1 | A: open the iPhone's **Settings > your name > Sign in with Apple** | The app is in the list |
| 2 | A: in the app, open **Settings > Delete account** | It says what will be deleted, and offers an export |
| 3 | A: tap **Export your log**, and save the file. Open it in Numbers | One row for each log |
| 4 | A: tap **Delete account**, and confirm with Apple | "Your account is deleted. If others made reports about you, those can stay on the server for up to a year." No sentence says that the Apple login may not be cancelled |
| 5 | A: tap **Keep the log on this phone** | The log is still in Tracker |
| 6 | A: look at the iPhone's **Sign in with Apple** list again | The app is gone |
| 7 | B: open the app, still signed in, and pull down on the Friends tab | A is no longer in the list of friends |
| 8 | Supabase dashboard: look at **Authentication > Users**, and at the tables `profiles`, `entries`, `friend_links`, `reports`, and `push_tokens` | Nothing of A is left, except reports about A |
| 9 | Supabase dashboard: run `select count(*) from auth.audit_log_entries where payload::text like '%<A's user ID>%';` | 0, because the server deletes the login history with the account. Write down the number. The lawyer needs to know if old login entries stay |

Then make a new account on A, and delete it again, but close Apple's sheet in step 4. Expect "The Apple sign-in did not finish", and **Delete account anyway** must still work.

Then do it with an account that uses only Google, and with one that uses only an email. The app must ask once more, without Apple's sheet. No sentence may say anything about an Apple login.

## 5. The log is locked with the phone

The simulator skips one of these tests, so this needs a real iPhone with a passcode.

1. Connect phone A to the Mac. Unlock it. Turn on **Developer Mode** in **Settings > Privacy & Security**.
2. Find its name with `xcrun xctrace list devices`.
3. Run this from the project folder:

	```sh
	xcodebuild test -project PoopPal.xcodeproj -scheme PoopPal \
		-destination 'platform=iOS,name=<iPhone name>' \
		-only-testing:PoopPalTests/StorageTests -allowProvisioningUpdates
	```

4. Expect `TEST SUCCEEDED`. Check that "every file is locked with the phone" says **passed** and not **skipped**.
5. Log a poop, lock the phone in the middle of the questions, wait a minute, and unlock it. The flow must continue and save.
6. Restart the phone, and wait on the lock screen for 2 minutes. Unlock it and open the app. The log must be complete.

## 6. Every screen with VoiceOver

Turn on VoiceOver: **Settings > Accessibility > VoiceOver**. Swipe right to move, and double-tap to choose. Turn on **Screen Curtain** (tap three times with three fingers) for the log flow.

On December 25, 2026, a temporary test on the simulator opened almost all of these screens, at the normal and the largest text size, and read what VoiceOver gets: names, values, and order. It found five problems, and they are fixed. It did not hear VoiceOver, and it did not use dark mode or Reduce Motion, so this test is still open.

For each screen, check four things: every item is read, the order makes sense, the words explain the action, and you never get stuck.

- [ ] Age question, with **Yes** and with **No**
- [ ] Home: before a log, after **Not yet**, after two logs
- [ ] Log flow: shape, size, color, done. You must be able to log a poop without seeing the screen
- [ ] A red poop: the question, an answer, and the health message
- [ ] Log symptoms only, with several symptoms
- [ ] Change the time, and add symptoms after a log
- [ ] Tracker: change the month, choose a day, edit, delete
- [ ] Your patterns, from the card below the calendar in Tracker, with 10 or more poops on at least 4 days. The charts must say their numbers
- [ ] Settings, your account, change the name, Privacy, export, sign-in with its email pages, and the name screen
- [ ] Invite a friend, accept an invite, a friend's page, change a level
- [ ] Report, block, and the list of blocked people
- [ ] Delete account

Then repeat the first four with the largest text size, with dark mode, and with Reduce Motion. Nothing may be cut off.

## 7. Backup and iPad

1. After a few logs without an account, make an iCloud backup of phone A. Restore it to phone B, and open the app. The log must be **empty** there.
2. Open the app on any iPad, and visit every tab. App Review may test there.

## 8. The age check

This needs iOS 26.2 or later, and a build from Xcode 26.2 or later. Apple's [Sandbox](https://developer.apple.com/documentation/storekit/testing-age-assurance-in-sandbox) lets a test account stand in for a place with such a law.

| | Choose this in the Sandbox | Expect after **18 or over** |
|---|---|---|
| 1 | An adult in Texas | The app opens, and does not ask again |
| 2 | Someone from 13 to 17 in Texas | The app opens without the Friends tab, and Settings offers no backup |
| 3 | Someone who signed in as an adult, and is from 13 to 17 in Texas at the next start | A page offers to delete the account. No new log is uploaded |
| 4 | Someone under 13 in Texas | "PoopPal is for people who are 13 or over" |
| 5 | A person who does not share the age range | "Your age range was not shared". The app stays closed |
| 6 | No place with such a law | The app opens, and iOS asks nothing |

# TestFlight plan

[Apple's overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/): up to 100 people from your own team, up to 10,000 others, and 90 days for each build. The first build for outside testers goes through a review. Guideline 2.2 forbids payment for testers.

| Stage | Who | How long | Ends when |
|---|---|---|---|
| 1 | You, on two iPhones | 2 to 3 days | Tests 1 to 8 pass |
| 2 | 5 to 10 adults you know, in pairs of friends | 2 weeks | No crash and no lost log for 7 days, and every pair has used sharing |
| 3 | 20 to 50 adults, with different iPhones and iOS versions. Include VoiceOver users | 2 weeks | No open problem that loses data, shares too much, or shows a wrong health message |

These numbers are our suggestion, not an Apple rule.

**Before stage 2:** a doctor should have reviewed the messages, because testers will read them about their own health. Ask the lawyer whether testers need the final privacy policy. The privacy policy page must be live. In App Store Connect, open **TestFlight > Test Information** and fill in the beta description, the feedback email, and the contact for the review ([Apple's steps](https://developer.apple.com/help/app-store-connect/test-a-beta-version/provide-test-information/)).

Text for **What to Test**:

```text
Thank you for testing. This test is for people who are 18 or over.

Please use the app every day for two weeks:
1. Log each poop. Try it once without an account.
2. Turn on backup in Settings.
3. Add one friend who also tests. Change what you share with them.
4. After 10 logs, tap the card below the calendar in Tracker to see your patterns.
5. Export your log, and tell us if the file is right.

This test version can have mistakes. Do not use it to decide about your health. If you feel ill, contact a doctor. In an emergency, call your local emergency number.

Please send no health details with your feedback, and check that screenshots show nothing private.
```

## Form for testers

Copy this into a form tool or an email. It asks for no name and no health details.

1. Which iPhone and iOS version do you use?
2. Do you use VoiceOver, large text, or another accessibility setting?
3. How many taps felt like too many when you logged a poop? Where?
4. Did you ever lose a log, or see a wrong one? What did you do just before?
5. Before you turned on backup, did you understand who can read your log? Say it in your own words.
6. What can your friend see about you right now? Then check in the app. Were you right?
7. Did a health message appear? Do **not** say why. Was it clear, frightening, or annoying?
8. Did anything feel embarrassing, for example on the lock screen?
9. What nearly made you stop using the app?
10. Would you keep it after the test? Yes, no, or maybe, and why?

Question 6 matters most. If more than one person is wrong, change the sharing screen before launch.
