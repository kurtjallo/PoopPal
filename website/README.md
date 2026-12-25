# Website

A static site for Cloudflare Pages: plain HTML and CSS, with one small script on the invite page. You fill in one file, and two commands do the rest. You need Node.js 22 or later. There is nothing to install.

| Path | Purpose |
|---|---|
| `settings.txt` | Every value that only the owner knows, such as the app name and the domain |
| `public/` | The pages, with `{{NAME}}` where a value from `settings.txt` goes |
| `build.mjs` | Checks the values and writes the finished site to `dist/`, which Git ignores |
| `check.mjs` | Compares a running site with `dist/`: pages, links, headers, and the Apple link file |
| `publish.sh` | Builds, runs every check, asks you, and puts the site online |
| `tests/` | Tests for all of this, and for the words and links that must match the app |

The pages are `/`, `/privacy/`, `/support/`, and `/i/`. The last one opens when someone taps an invite link and does not have the app. `/.well-known/apple-app-site-association` tells iPhones that the app opens `/i/` links.

## Publish

1. Fill in `settings.txt`. Notes in the file explain each value.
2. Run `node website/build.mjs`. It lists each missing or wrong value. Repeat until it says that the site is built.
3. **Get the privacy policy reviewed by a lawyer.** Nobody has reviewed it yet. The note at the top of `public/privacy/index.html` lists what to ask. The build removes that note.
4. One time only, connect Cloudflare and create the project:

	```sh
	npx wrangler@4 login
	npx wrangler@4 pages project create <PAGES_PROJECT> --production-branch main
	```

5. Run `website/publish.sh`. It shows the target, and it uploads only after you type the domain.
6. The first time, the last check fails, because the domain is not connected yet. In the Cloudflare dashboard, open the Pages project and add the domain under **Custom domains**. Keep Web Analytics off. If the domain is on Cloudflare, also turn off **Email Address Obfuscation**, because it changes the pages.
7. When the domain is active, run `node website/check.mjs https://<domain>`.
8. Add `INVITE_DOMAIN = <domain>` to `Config/Local.xcconfig`, and build the app again. On a real iPhone, tap an invite link in Messages, once with the app installed and once without it.

For every later change, run `website/publish.sh` again. Apple can take a day to notice a change in its link file.

### Add the App Store link

App Store review needs a live privacy policy and support page, so the site goes live first and says that the app cannot be downloaded yet. When it can be, fill in `APP_STORE_LINK` and publish again.

## Change things

- **The name:** change `APP_NAME` in `settings.txt`. The bundle ID and the link type `com.kurtjallo.pooppal` stay the same.
- **The picture:** replace `public/pal.svg`. Any shape fits, because the CSS keeps it inside a square box.
- **The privacy policy:** compare it with the code each time the app or the server stores something new. Update `LAST_UPDATED`.
- **A part that depends on a value:** `<!-- if NAME -->`, `<!-- else -->`, and `<!-- end -->`. See `build.mjs`.

Run the tests with `node --test website/tests/*.test.mjs`.

To look at the built site, run `npx wrangler@4 pages dev website/dist --port 8788`, and then open `http://localhost:8788`.

## Invite links

A link looks like `https://<domain>/i/#<code>`. Browsers do not send the part after `#`, so the code never reaches the server or its logs. Do not move it into the path or after a `?`.

The app opens an invite in two ways:

- **The link itself,** through the Associated Domains entry `applinks:<domain>`.
- **The button on `/i/`,** which opens `com.kurtjallo.pooppal://i/#<code>`. The button cannot use the `https` link, because Safari keeps links to the same site in the browser.

Another app could register the same link type and receive the code. The code works once and expires after 48 hours, and the app asks before it accepts an invite.
