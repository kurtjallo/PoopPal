# Website

A static site for Cloudflare Pages: plain HTML and CSS, with one small script on the invite page. Cloudflare serves the `public/` folder as it is. There is no build step.

| Path | Purpose |
|---|---|
| `/` | What the app does |
| `/i/` | Opens when someone taps an invite link and does not have the app |
| `/privacy/` | Privacy policy. A lawyer must review it before launch. |
| `/support/` | Common questions, and how to delete data |
| `/.well-known/apple-app-site-association` | Tells iPhones that the app opens `/i/` links |
| `_headers` | Security headers, and the JSON type for the file above |

## Before launch

Run this check from the repository root. It lists what is missing, and fails until nothing is left:

```sh
website/check-placeholders.sh
```

| Placeholder | What to supply |
|---|---|
| `PoopPal` | The final app name. This is a working name, so the check reports it too. |
| `[[DOMAIN]]` | The website domain, without `https://` |
| `[[APPLE_TEAM_ID]]` | The 10-character team ID from the Apple Developer account |
| `[[LEGAL_NAME]]` | The person or company that runs the app |
| `[[CONTACT_EMAIL]]` | The address for support and privacy requests |
| `[[POSTAL_ADDRESS]]` | The postal address for the privacy policy |
| `[[EFFECTIVE_DATE]]`, `[[LAST_UPDATED]]` | The privacy policy dates |
| `[[HOSTING_REGION]]` | Where Supabase stores the data, such as a country |
| `[[LOG_RETENTION]]` | How long Supabase and Cloudflare keep technical logs |
| `[[BACKUP_RETENTION]]` | How long deleted data stays in Supabase backups |
| `[[APP_STORE_LINK]]` | See "Add the App Store link" below |

To replace a value everywhere, for example the domain:

```sh
grep -rl '\[\[DOMAIN\]\]' website/public | xargs perl -pi -e 's/\[\[DOMAIN\]\]/example.com/g'
```

In a Perl replacement, write `@` as `\@` and `/` as `\/`.

To replace the working name but keep the bundle ID `com.kurtjallo.PoopPal`:

```sh
grep -rl PoopPal website/public | xargs perl -pi -e 's/(?<!\.)PoopPal/New Name/g'
```

### Add the App Store link

`index.html` and `i/index.html` say that the app cannot be downloaded yet. When it can be, replace each `[[APP_STORE_LINK]]` comment and the paragraph after it with this, using the real address:

```html
<p><a href="https://apps.apple.com/app/idAPP_ID">Get the app on the App Store</a></p>
```

App Store review needs a live privacy policy and support page, so the site goes live before this step. Until then, `[[APP_STORE_LINK]]` is the only item that the check may still list.

## Deploy

1. Fill in the placeholders and get the privacy policy reviewed.
2. Run `npx wrangler login`, and then `npx wrangler pages project create <project>`.
3. Run `npx wrangler pages deploy website/public --project-name <project>`.
4. In the Cloudflare dashboard, add the domain to the Pages project.
5. Keep Cloudflare Web Analytics off. In the domain's settings, turn off **Email Address Obfuscation**, which adds a script to pages with an email address.
6. Check the app link file. The answer must be status 200 with `content-type: application/json`, and no redirect:

	```sh
	curl -i https://<domain>/.well-known/apple-app-site-association
	```

7. On a real iPhone, tap an invite link in Messages, once with the app installed and once without it.

## Invite links

A link looks like `https://<domain>/i/#<code>`. Browsers do not send the part after `#`, so the code never reaches the server or its logs. Do not move it into the path or after a `?`.

The app must support both ways in:

- **The link itself.** Add the Associated Domains entry `applinks:<domain>`.
- **The button on `/i/`.** It opens `com.kurtjallo.pooppal://i/#<code>`. Register the URL scheme `com.kurtjallo.pooppal` in the app. The button cannot use the `https` link, because Safari keeps links to the same site in the browser.

Another app could register the same scheme and receive the code. The code works once and expires after 48 hours, and the app must still ask before it accepts an invite.

## Preview

```sh
npx wrangler pages dev website/public --port 8788
```
