# From today to the App Store

One list for the owner, written on December 24, 2026. Do the steps in order. Steps in the same stage can run at the same time.

| Document | For |
|---|---|
| [app-store.md](app-store.md) | Everything to paste into App Store Connect |
| [app-review-risks.md](app-review-risks.md) | What Apple could reject, with proof |
| [doctor-review.md](doctor-review.md) | A doctor, about 30 minutes |
| [legal-review.md](legal-review.md) | A lawyer |
| [testing.md](testing.md) | Tests on real iPhones, and TestFlight |

No doctor, lawyer, or tester has checked anything yet.

## Stage 1: Start now, all at the same time

These take the longest because they depend on other people.

- [ ] **Choose the name and the icon** (POOP-014). Unlocks: domain, listing, screenshots, trademark check.
- [ ] **Find a lawyer.** Fill in the placeholders at the top of [legal-review.md](legal-review.md) and send it. Ask for the four decisions in Part 2 first. Unlocks: company or person, countries, age check, medical device answer.
- [ ] **Find a doctor** who treats adults, such as a family doctor or a gastroenterologist. Send [doctor-review.md](doctor-review.md) as a PDF. Unlocks: TestFlight with other people.
- [ ] **Fix the app items** that need no decision, in [app-review-risks.md](app-review-risks.md): 7, 9, 10, 11, 12, and 17. Item 7 needs the doctor's words.

**Do not pay Apple yet.** The lawyer's answer decides whether you join as a person or a company.

## Stage 2: Accounts

- [ ] **If the lawyer says so, create the company.** Then get its D-U-N-S number, a public website, and an email address on its domain ([Apple's list](https://developer.apple.com/programs/enroll/)).
- [ ] **Buy the domain.** Needs the name.
- [ ] **Join the Apple Developer Program** (99 USD a year). Unlocks: Sign in with Apple, notifications, TestFlight.
- [ ] **Set up the server** (POOP-008, [server guide](../../supabase/README.md)). Choose the region with the lawyer. Accept Supabase's data processing agreement. Needs the Apple account.
- [ ] **Decide who reads reports,** and how fast. Write it down.

## Stage 3: Website and answers

The website and the app changes can run at the same time.

- [ ] **Publish the website** (POOP-013, [website guide](../../website/README.md)), with the privacy policy that the lawyer approved. Unlocks: invite links, privacy link in the app, TestFlight for others.
- [ ] **Add the privacy and support links to the app** (risks 1 and 10).
- [ ] **Apply the doctor's changes.** Then run `docs/launch/doctor-review.sh`. The packet gets a new version number. The doctor must confirm what changed.
- [ ] **Apply the lawyer's changes** to the consent screen, the age check, and the policy.
- [ ] **Put the name and icon into the app** (risks 2 and 3).

## Stage 4: Test on your own iPhones

- [ ] **Upload the first build.** Use Xcode 26.2 or later if the app uses Apple's age check. Set the version to `1.0`. Raise `CURRENT_PROJECT_VERSION` for every upload.
- [ ] **Run tests 1 to 7** in [testing.md](testing.md). Fix what fails, and repeat.

## Stage 5: TestFlight

- [ ] **Invite testers** in two stages, with the plan in [testing.md](testing.md). Needs: signed doctor review, live privacy policy, tests passed.

While the testers work:

- [ ] Fill in App Store Connect from [app-store.md](app-store.md). Run `docs/launch/check-listing.sh` after each text change.
- [ ] Compare the App Privacy answers with the final code. Ask the lawyer about the three marked answers.
- [ ] Take the screenshots.
- [ ] Prepare the test friend, the review links, and the video.
- [ ] In App Store Connect, answer the questions about the EU trader status and the medical device.

## Stage 6: Submit

- [ ] Compare the packet version in [doctor-review.md](doctor-review.md) with the version on the signed copy. They must be equal. `docs/launch/doctor-review.sh --check` must pass.
- [ ] Check the finished app file. After **Product > Archive** in Xcode, choose **Show in Finder** and run this on the archive. No line may be empty or show an error, and the last command must say `OK`:

	```sh
	app=$(ls -d "<archive>"/Products/Applications/*.app)
	for key in SupabaseURL SupabasePublishableKey InviteDomain CFBundleIcons.CFBundlePrimaryIcon.CFBundleIconName CFBundleShortVersionString; do
		echo "$key: $(plutil -extract $key raw "$app/Info.plist")"
	done
	plutil -lint "$app/PrivacyInfo.xcprivacy"
	```

- [ ] Run `website/check-placeholders.sh`. Only the App Store link may be left.
- [ ] Search this folder for `[[`. Nothing in the pasted texts may contain it.
- [ ] Read the [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) again if the date at the bottom is later than October 16, 2026. Read the [age rules page](https://developer.apple.com/support/age-assurance/) too, because it changes often.
- [ ] Choose **Manually release this version**. Then submit. Log a poop with the test friend every day until Apple answers.

## Stage 7: Release

- [ ] Release the app. Add the App Store link to the website.
- [ ] Remove the reviewers from the test friend's list.
- [ ] Read reports every day, and watch crashes in App Store Connect.
- [ ] Before any change to a health message, get the doctor's OK again. Before any new kind of data, update the privacy answers, `PrivacyInfo.xcprivacy`, and the policy together.

## What can stop the launch

1. The lawyer says that the app is a medical device in a launch country.
2. The lawyer says that the app must check ages with Apple's tool. This needs new code.
3. The doctor marks the packet "Not safe to launch".
4. Apple asks for a company account.

All four depend on Stage 1, so start there.
