# Publishing askyaway.app and support@askyaway.app

Step-by-step for the owner (S12). You do every step yourself, in the same Cloudflare account as
`data.askyaway.app`. Nothing secret goes into chat or into git.

The website is `web/`: static pages (landing, `/privacy`, `/contact`, `/s/<city_id>` sky card
pages, `/en/place/`). It sets no cookies and loads nothing from other sites. Cloudflare Pages hosts
it for free.

## 0. Before you publish

The texts are approved. In `docs/privacy.md` and `docs/privacy.nl.md`, replace `{{controller}}`
with the name you want to be known by as the maker (your name or a trade name) and `{{date}}` with
the publication date, or tell Claude both.

## 1. Build the site

In PowerShell, in the repository folder:

```powershell
npm run build --workspace web
```

The result is in `web\dist`.

## 2. Create the Pages project (once)

```powershell
npx wrangler pages project create askyaway --production-branch main
```

## 3. Upload

```powershell
npx wrangler pages deploy web/dist --project-name askyaway --branch main
```

Wrangler prints an address like `https://askyaway.pages.dev`. Open it and check the landing page,
`/privacy` and `/contact`. Repeat steps 1 and 3 whenever the site changes.

## 4. Connect askyaway.app

1. Cloudflare dashboard → **Workers & Pages** → **askyaway** → **Custom domains** →
   **Set up a custom domain**.
2. Enter `askyaway.app` → **Continue** → **Activate domain**. Cloudflare adds the DNS record and
   the certificate. This can take a few minutes.
3. Optional: add `www.askyaway.app` the same way.
4. Check: `https://askyaway.app/privacy` shows the privacy policy.

## 5. Forward askyaway.com to askyaway.app

If `askyaway.com` is in Cloudflare:

1. Select `askyaway.com` → **DNS** → add a record: type `A`, name `@`, IPv4 `192.0.2.1`,
   proxy **on** (orange cloud). Add the same for name `www`. The address is a placeholder; the
   redirect below answers before it is used.
2. **Rules** → **Redirect Rules** → **Create rule** → **Custom filter expression**: hostname
   equals `askyaway.com`, **Or** hostname equals `www.askyaway.com`.
3. Then: **Dynamic**, expression `concat("https://askyaway.app", http.request.uri.path)`, status
   **301**, preserve query string **on** → **Deploy**.

If `askyaway.com` is at another registrar, use that registrar's URL forwarding to
`https://askyaway.app` (permanent, 301).

## 6. support@askyaway.app

1. Select `askyaway.app` → **Email** → **Email Routing** → **Get started** / **Enable**.
   Cloudflare adds the MX and SPF records it needs; accept them.
2. **Destination addresses** → add your own inbox → confirm the mail Cloudflare sends you.
3. **Routing rules** → **Create address**: custom address `support`, action **Send to an
   email**, destination your inbox → **Save**.
4. Check: send a mail to support@askyaway.app from another account and see it arrive.

Replying goes from your own address; the app and the policy only show support@askyaway.app.

## 7. App Store Connect

Use these addresses where Apple asks:

- Privacy Policy URL: `https://askyaway.app/privacy`
- Support URL / contact: `https://askyaway.app/contact`
- Beta App Review contact email (TestFlight → Test Information): support@askyaway.app
