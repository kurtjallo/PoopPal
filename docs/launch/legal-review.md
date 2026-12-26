# Questions for a lawyer

Prepared on December 24, 2026, by the app's makers. This is not legal advice, and it draws no legal conclusions. No lawyer has reviewed it yet.

**Best reader:** a lawyer for privacy and consumer health apps in the country where the owner lives, who can also call on US, UK, and EU help.

How to read the marks:

- **[Read]** We opened the linked official page on December 24, 2026.
- **[Not opened]** The official site refused our tool, or we saw only a search summary or another firm's summary. Please check it first.

## Part 1: The facts

### Who runs it

| | |
|---|---|
| Owner | `[[LEGAL_NAME]]`, a `[[PERSON OR COMPANY]]` in `[[COUNTRY, STATE]]` |
| Launch countries | `[[COUNTRIES]]`. Not decided |
| Money | Free. No ads, purchases, or sale of data |
| Expected users in the first year | `[[ESTIMATE]]` |
| Server region | `[[HOSTING_REGION]]`. No server exists yet |

### What the app does

PoopPal is an iPhone app for people of 13 and over. From 13 to 17, the log stays on the phone: there is no account, no friends, and no health messages from adult sources. They log each poop with a shape, size, color, and time, and they can add symptoms such as visible blood, severe pain, or confusion. Fixed rules on the phone may show what a public health source says, such as "NIDDK says adults with six or more loose stools a day should talk with a doctor right away". [The doctor packet](doctor-review.md) lists every message. The app does not store or upload these messages.

Without an account, the log stays on the phone. With an account, a copy goes to our server, and people can add friends.

### What the server holds, and for how long

This list comes from the database file and the app's code.

| Data | Kept until | Friends can see it |
|---|---|---|
| Every log: time, shape, size, color, cause of a red or black color, symptoms, on your period or not | The person deletes the log or the account | Only what the person chose, for today, and the time of the last poop. Never symptoms or a period |
| ID numbers of deleted logs, with no content | The account is deleted | No |
| Email from Apple (which can be a hidden one), from Google, or typed, and the ID of Apple or Google | The account is deleted | No |
| With Google: the name on the Google Account, and a link to its picture | The account is deleted | No |
| With a password: a hash of it, and a hash of the last code that we emailed | The account is deleted | No |
| Display name, time zone, pause setting | The account is deleted | The name |
| Friends, and the sharing level in each direction | Removed, blocked, or account deleted | Each friend sees the friendship |
| Invites, as scrambled codes | The next invite after they end, or account deletion | No |
| Blocks | Unblocked, or **either** account deleted | No |
| Reports: who, about whom, up to 500 characters of text, and when | The **reporter's** account deleted. A report about a deleted account is deleted one year after it was made. A report about an account that still exists has no end date | No |
| Notification address of each phone | Turned off, signed out, or account deleted | No |
| IP address and phone software name of each login | Sign-out or account deletion. By default, a login never ends ([Supabase](https://supabase.com/docs/guides/auth/sessions), [code](https://github.com/supabase/auth/blob/master/internal/models/sessions.go)) [Read] | No |
| Supabase's technical logs | 1 to 90 days, depending on the plan ([Supabase](https://supabase.com/docs/guides/monitoring-and-debugging/logs)) [Read] | No |
| Daily backups | 7 days (Pro) to 30 days (Enterprise) ([Supabase](https://supabase.com/docs/guides/platform/backups)) [Read] | No |

**Not confirmed:** whether Supabase's login history table keeps entries, with IP addresses, after an account is deleted. The owner must check this on the real server.

### Who else handles the data

- **Supabase** hosts everything above. Its [data processing agreement](https://supabase.com/legal/dpa) calls Supabase a processor, and it lists health data as possible sensitive data. [Read] The owner must accept it.
- **Apple** handles the login and delivers notifications, which hold the text "You have an update from" and the sender's name.
- **Google** handles the login of people who choose it. It learns that they use the app, and it gets nothing from the log.
- **An email service** will send the codes to people who use an email and password. It gets the address and the code. The owner has not chosen it yet. It needs a data processing agreement too, and the policy must then name it.
- **Cloudflare** will host the website. It receives IP addresses, but no logs and no invite codes.
- **Cloudflare** also checks for robots (Turnstile) before the server sends an email, and before a sign-in with a password. It gets the IP address, the browser name, features of the connection (a TLS fingerprint), and the website domain. It gets no email address, password, or log. Its [notice](https://www.cloudflare.com/turnstile-privacy-policy/) says that it is a processor for the check, and a controller when it uses the same data to improve the check. [Read] People who use Apple or Google never meet it.
- The data is **not** end-to-end encrypted. The team, Supabase, and anyone with a legal order could read it. The app says the first two of these before the first upload.

### Consent today

1. Before the first upload, one screen lists what is stored, what friends see, who could read it, and how to stop. Below it is: "If you continue, you agree that we store this data for you." Then come the buttons for Apple, Google, and email. A build can hide the last two.
2. Before adding a friend, one screen says what each side will see. The default level is **Times**: how many poops today, the time of each, and the time of the last one.
3. The first screen asks "How old are you?". Where Apple says that a law asks for it, the app also checks the age range with Apple. Elsewhere, the answer is not checked.

The screen in step 1 now also lists the friend list, blocks, reports, and the IP address, and it names Supabase, Apple, Google, and Cloudflare. No lawyer has read these words yet. See question 37.

## Part 2: Decisions we need first

These four block the launch. The rest can follow.

1. **Where can we launch first?** Is there a smaller first list of countries or states that lowers the risk, for example without the EU and the UK?
2. **Is the app a medical device** in the launch countries? See Part 5. Apple asks this before release.
3. **Is "How old are you?" enough,** or must the app use Apple's age check? See Part 4.
4. **Must a company submit the app?** Apple's guideline 5.1.1(ix) says that apps that "require sensitive user information should be submitted by a legal entity that provides the services, and not by an individual developer" ([Apple](https://developer.apple.com/app-store/review/guidelines/)). [Read] Does this apply, and does a company also protect the owner?

## Part 3: Health data and privacy laws

### United States

**Washington, My Health My Data Act** ([RCW 19.373](https://app.leg.wa.gov/RCW/default.aspx?cite=19.373&full=true)) [Read]. In force for small businesses since June 30, 2024. Its text:

- lists "bodily functions, vital signs, symptoms" as health data
- covers small businesses, with fewer duties delayed but no size limit
- asks for consent to collect, and for a "separate and distinct" consent to share, unless this is needed for a service that the person asked for
- asks for a separate health data policy, linked from the home page. For an app, "homepage" also means the download page and a link inside the app
- gives a right to deletion that reaches backups, within 6 months
- makes a violation an unfair act under the state's consumer law, [RCW 19.86](https://app.leg.wa.gov/RCW/default.aspx?cite=19.86)

The [attorney general's answers](https://www.atg.wa.gov/protecting-washingtonians-personal-health-data-and-privacy) say that this policy must be a separate link with nothing extra in it. [Read]

Questions:

5. Does the consent screen meet the rules for content and form? What must change?
6. Is showing poop times to a chosen friend "sharing"? If so, is accepting the invite a separate consent, or is it needed for the requested service?
7. Must we publish a separate health data policy, and link it in the app and on the App Store page?
8. "Regulated entity" means a "legal entity". Does the act cover an individual owner?

**Nevada** ([NRS 603A](https://www.leg.state.nv.us/NRS/NRS-603A.html), from SB 370) [Not opened]. Summaries describe consent and policy duties since March 31, 2024.

**Connecticut** ([attorney general](https://portal.ct.gov/ag/sections/privacy/the-connecticut-data-privacy-act)) [Read]. The page says that its health data rules apply to every size of business, and that a processor needs a written contract.

**New York**: news reports say that the governor vetoed a health privacy bill for the second time in December 2026. [Not opened]

**Other states**: general privacy laws often treat health data as sensitive, and some have no size limit for that part.

9. Which other states matter for a very small, free app? Do California's medical privacy law (CMIA) or CCPA apply?
10. Can one strict policy cover all states?

**FTC Health Breach Notification Rule** ([16 CFR 318](https://www.ecfr.gov/current/title-16/chapter-I/subchapter-C/part-318)) [Read]. The current version took effect on July 29, 2024. It covers a "personal health record" that "has the technical capacity to draw information from multiple sources". Notices to people are due within 60 days. "Unauthorized acquisition" can include sharing without permission, not only hacking.

11. Does the rule cover this app? It takes data from the person, from friends, and from Apple's login, but not from Apple Health or other devices.
12. Can you give us a one-page plan for a data breach, for every launch country?

**HIPAA**: we have no contract with any doctor, hospital, or insurer.

13. Please confirm that HIPAA does not apply. Does the paid doctor review change anything?

### European Union

[GDPR, Regulation 2016/679](https://eur-lex.europa.eu/eli/reg/2016/679/oj) [Not opened today]. Article 9 covers health data.

14. Is the consent "explicit" enough for Article 9? Should backup and friend sharing have separate consents?
15. Do we need a representative in the EU (Article 27), an impact assessment (Article 35), and records (Article 30)?
16. Which age applies? Only people of 18 and over can send data to the server.
17. What must we have in place if the data is stored outside the EU?
18. Is the owner a "trader" under the Digital Services Act? If yes, Apple shows an address, phone number, and email in the EU store ([Apple](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)). [Read]

### United Kingdom

[UK GDPR, Article 9](https://www.legislation.gov.uk/eur/2016/679/article/9) [Read].

19. Do we need a UK representative, an impact assessment, and the ICO fee?

**Online Safety Act 2023.** [Section 3](https://www.legislation.gov.uk/ukpga/2023/50/section/3) covers a service where content from one user "may be encountered by another user". [Schedule 1](https://www.legislation.gov.uk/ukpga/2023/50/schedule/1) lists the exempt kinds. [Read] In this app, friends see a name and poop data. There are no messages, posts, or photos.

20. Is the app a regulated "user-to-user service"? If yes, what is the smallest set of duties, such as a written risk assessment?

### Canada

- **PIPEDA**: the regulator says that express consent is generally needed for sensitive information, and that health information generally is sensitive ([consent guide](https://www.priv.gc.ca/en/privacy-topics/collecting-personal-information/consent/gl_omc_201805/)). Breaches with a "real risk of significant harm" must be reported, and all breaches recorded ([breach guide](https://www.priv.gc.ca/en/privacy-topics/business-privacy/breaches-and-safeguards/privacy-breaches-at-your-business/gd_pb_201810/)). [Read]
- **Quebec, Law 25**: the regulator says that an assessment is needed before personal information leaves Quebec ([CAI, in French](https://www.cai.gouv.qc.ca/protection-renseignements-personnels/sujets-et-domaines-dinteret/principaux-changements-loi-25)). [Read]

21. What do we need for Quebec: an assessment, a named privacy officer, and French texts?
22. Do provincial health privacy laws apply to an app that is not a health care provider?

## Part 4: Age

The app is for people of 13 and over. Accounts, friends, and health messages are for adults, because the medical sources describe adults. The app asks one question. Where Apple says that a law asks for it, the app also gets the age range from Apple, and the younger answer counts. It does not open for someone under 13 or for someone who does not share it. If Apple gives no answer, the person's own answer counts, and the app checks again at each start.

Apple says: "If my app is rated 18+, do I still need to implement the Declared Age Range API? **Yes.** In regions where legally required, you need to check the age of the people using your app" ([Apple, seen December 24, 2026](https://developer.apple.com/support/age-assurance/)). [Read] The app uses this API since POOP-027. Apple says that the tools need Xcode 26.2 or later.

| Place | Status on December 24, 2026 | Source |
|---|---|---|
| Texas, SB 2420 | In use for new Apple Accounts since June 4, 2026. A court blocked the law in December 2025. Reports say that an appeals court lifted the block in June 2026 while the case continues, with no final decision found. Developer duties are in sections 121.051 to 121.056 | [Law](https://capitol.texas.gov/tlodocs/89R/billtext/html/SB02420F.HTM) [Read], Apple page above [Read], court status [Not opened] |
| California, AB 1043 | Starts January 1, 2027. Summaries say that developers must ask for an age signal, and that AB 1856 changed the law in 2026 | [AB 1043](https://leginfo.legislature.ca.gov/faces/billNavClient.xhtml?bill_id=202520260AB1043) [Not opened], Apple page [Read] |
| Alabama, HB 161 | Starts January 1, 2027. Apple has paused its tools because rules are still being written | Apple page [Read] |
| Utah, HB 498 | Developer duties start May 6, 2027 | [Law](https://le.utah.gov/Session/2026/bills/enrolled/HB0498.xml) [Read] |
| Louisiana, HB 977 (Act 185) | Signed May 15, 2026. Summaries say that the main parts start July 1, 2027 | [Status page](https://legis.la.gov/legis/BillInfo.aspx?s=26RS&b=HB977) [Read], dates [Not opened] |
| Australia, Brazil, Singapore | Apple blocks 18+ apps until it confirms that the person is an adult. Developers "may have separate obligations" | [Apple, February 24, 2026](https://developer.apple.com/news/?id=f5zj08ey) [Read] |

23. In which launch places must the app ask Apple for the age before it opens?
24. What must the app do if Apple reports a minor, or if the person refuses to share an age?
25. Is a log that never leaves the phone enough protection for people from 13 to 17?
26. Is a list of launch places without these laws a sensible first step?
27. What must we do with data if we learn that a person with an account is under 18?

## Part 5: The medical device line

Facts that point **toward** a device: the app reacts to symptoms of one person, names urgent signs, and says "Get emergency help now". Some limits are our own.

Facts that point **away**: it names no disease, gives no diagnosis, treatment, or medicine, repeats public advice with a link, measures nothing, and uses no AI. Its main job is a log.

- **US, FDA**: software that helps patients "organize and record their health information" is not a device ([FDA questions and answers](https://www.fda.gov/medical-devices/software-medical-device-samd/your-clinical-decision-support-software-it-medical-device)). For some low-risk software that is a device, the FDA does not enforce the rules ([FDA overview](https://www.fda.gov/medical-devices/digital-health-center-excellence/device-software-functions-including-mobile-medical-applications)). The policy for wellness products changed in January 2026 ([FDA policy](https://www.fda.gov/regulatory-information/search-fda-guidance-documents/general-wellness-policy-low-risk-devices)). [Read, summary pages only]
- **EU**: guidance MDCG 2019-11, changed in June 2025 ([Commission](https://health.ec.europa.eu/latest-updates/update-mdcg-2019-11-rev1-qualification-and-classification-software-regulation-eu-2017745-and-2025-06-17_en)). [Page read, guidance not]
- **UK**: the MHRA has a separate page about symptom checkers ([MHRA](https://www.gov.uk/government/publications/medical-devices-software-applications-apps)). [Page read, appendix not]
- **Canada**: guidance on software as a medical device, which excludes some wellness apps ([Health Canada](https://www.canada.ca/en/health-canada/services/drugs-health-products/medical-devices/application-information/guidance-documents/software-medical-device-guidance-document.html)). [Read]

28. Is the app a device in each launch place? If it is close, which words or features should change?
29. Would it help to show general information on a page, without reacting to a person's own log?
30. Which "intended use" sentence should we use everywhere, including the App Store text?
31. What is the owner's liability if the app shows nothing and a person is ill? What insurance do you suggest?

## Part 6: Reports, retention, and safety

- Anyone can report a friend with up to 500 characters. The app says that the team reads each report. It sends no alert to the team.
- When the reporter deletes the account, the report disappears. A report about a deleted account stays for up to one year after it was made, with the name at that time. A person can delete the account, return with a new one, and is no longer blocked.
- A partner, parent, or employer could pressure someone to share. People can pause all sharing, and friends then see "Not sharing", the same as for the level Nothing.

32. May we, or must we, keep reports and blocks after an account is deleted? For how long, and in what form?
33. Reports can hold serious claims about a person who is not told. What must we do when that person asks for their data?
34. When must we contact the police or answer them?
35. How long may we keep logs of an account that nobody uses? Today there is no limit.
36. A deleted account stays in backups for some days. Is the text in the privacy policy enough?

## Part 7: Texts and rights

37. Please review the [privacy policy draft](../../website/public/privacy/index.html), the consent screen (`PoopPal/Settings/PrivacyPoints.swift`), the invite screen (`PoopPal/Friends/InviteView.swift`), and the [App Store text and privacy answers](app-store.md). Apple's guideline 5.1.1(i) also wants the policy to confirm that each third party gives the same or equal protection. The draft does not say this yet.
38. Do we need our own terms of use? The app has none, so Apple's standard license applies.
39. **The Bristol stool chart.** The app uses the chart's seven types with its own names, drawings, and close descriptions, such as "Fluffy pieces with ragged edges". The [Rome Foundation](https://theromefoundation.org/resources/bristol-stool-form-scale/) marks its version "All Rights Reserved" and asks for a license for research. [Not opened] Do we need a license, or other words?
40. Is the name "PoopPal" free to use as a trademark in the launch places? Nobody has checked. Risk 3 in [our list](app-review-risks.md) names four apps with the same main name.
41. Are the brand names "Pepto-Bismol", "NIDDK", and "Cleveland Clinic" in the app acceptable?
42. Cloudflare is a controller for a part of the check for robots (see "Who else handles the data"). Are the words in the policy and on the consent screen enough for that? The app loads the check only after the person agreed on that screen and tapped a button.

## Please return

For each number: **OK**, **change this**, or **does not apply**, with the date and the places it covers. Mark what blocks the launch and what can wait. If you agree that the app may say that a lawyer reviewed it, write the exact words. Otherwise it will say nothing.
