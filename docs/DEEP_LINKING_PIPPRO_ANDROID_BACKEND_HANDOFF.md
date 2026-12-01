# PipPro Android Deep Linking: Backend Handoff

Scope: **PipPro app (Android only)** on domain **`my.pipze.com`**. iOS and Tenax come later.
Full reference spec: `docs/DEEP_LINKING_BACKEND_SPEC.md`. This file lists only what backend needs to do now.

## 1. App details

| Item | Value |
|---|---|
| App name | PipPro |
| Android package (application ID) | `com.pippro.app` |
| Deep-link domain | `my.pipze.com` |
| API base | `https://my.pipze.com/api/` |
| `brand` value the app sends in API calls | `proactive` (please also accept `pippro` as an alias) |
| Play Store URL | `https://play.google.com/store/apps/details?id=com.pippro.app` |
| Paths the app opens | `/ref/*`, `/register*`, `/reset-password*`, `/verify-email*`, `/app/*` |

## 2. Current server status (checked 2026-11-30)

| URL | Expected | Today |
|---|---|---|
| `GET /.well-known/assetlinks.json` | 200, `application/json`, our JSON | 200 but returns the web app HTML. **Must fix** |
| `GET /ref/ABC123` | Landing page, redirects Android to Play Store | Generic web app HTML |
| `GET /app/x` | Simple "Open / Get the app" page | **500 Internal server error** |
| `POST /api/deeplink/deferred/claim` | Claim API (§5) | 404, route not found |
| `POST /api/deeplink/attribution` | Attribution API (§6) | 404, route not found |

## 3. Task 1 (mandatory): host `assetlinks.json`

URL: `https://my.pipze.com/.well-known/assetlinks.json`

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.pippro.app",
      "sha256_cert_fingerprints": [
        "<PIPPRO_PLAY_SIGNING_SHA256>",
        "<PIPPRO_UPLOAD_SHA256>",
        "3C:61:B7:AB:29:E4:59:13:6C:F6:97:F6:19:81:D8:14:B6:03:84:42:DA:10:CC:59:2A:39:F5:D6:CB:C0:CD:48"
      ]
    }
  }
]
```

Fingerprints:
- `<PIPPRO_PLAY_SIGNING_SHA256>`: Google Play App Signing key. **Required for the live Play Store app.** Mobile team will send it.
- `<PIPPRO_UPLOAD_SHA256>`: upload key. Mobile team will send it.
- `3C:61:...:CD:48`: debug key, for local testing only. Remove it before or after the production rollout.

You can deploy now with only the debug fingerprint for local testing, and add the other two when we send them.

Hosting rules (Android fails silently if any is wrong):
- Exactly `https://my.pipze.com/.well-known/assetlinks.json`, valid HTTPS certificate.
- HTTP `200` with header `Content-Type: application/json`.
- **No redirects** (no http→https, www, locale or trailing-slash redirect).
- No auth, cookies, WAF/Cloudflare bot challenge or geo blocking on `/.well-known/*`.
- The SPA catch-all route must **not** handle `/.well-known/*`. Today it does, which is why HTML comes back.

nginx example (put it above the SPA `location /` block):
```nginx
location = /.well-known/assetlinks.json {
    default_type application/json;
    try_files $uri =404;
}
```

Laravel example (outside `auth`, locale and redirect middleware):
```php
Route::get('/.well-known/assetlinks.json', fn () =>
    response()->file(public_path('.well-known/assetlinks.json'), ['Content-Type' => 'application/json']));
```

**Shared domain:** Pipze, iQuote and Vantage also run on `my.pipze.com`. If any of those apps needs links later, add another object to this same array. Do not replace the file.

**Path conflict check:** once the app is installed, any link under `/ref`, `/register`, `/reset-password`, `/verify-email` or `/app` opens the app instead of the website. Please confirm no web-only page lives under these paths.

## 4. Task 2: landing pages (app not installed)

When the app is installed, Android opens the app and the server never sees the request. When it is not installed, the browser loads these pages.

### `GET /ref/{code}`
1. Validate the code (same logic as `GET /api/ibm/referral-registration/check/{code}`). Invalid code: show a friendly page and continue without a referral.
2. Insert a `referral_clicks` row (§7) with `click_id` (UUID), brand, code, IP, user agent, OS version, device family.
3. JS on the page posts `timezone`, `language`, `screen_w`, `screen_h`, `pixel_ratio` to `POST /api/deeplink/click/{click_id}/enrich`.
4. Android user agent: after the enrich call (or a 1.5 s timeout) redirect to:
   ```
   https://play.google.com/store/apps/details?id=com.pippro.app&referrer=ref_code%3D<CODE>%26click_id%3D<CLICK_ID>
   ```
   The app reads `ref_code` and `click_id` from the Play install referrer. Keep these exact key names.
5. Desktop or other: redirect to the existing web registration page with `?ref=<code>`.
6. Also show an "Open in app" button linking to `https://my.pipze.com/ref/<code>`.

### Other paths
- `/register?ref=<code>`: existing web register page with `ref` prefilled. The app also accepts `ref_code`.
- `/reset-password?...` and `/verify-email?...`: existing web pages keep working.
- `/app/*`: fix the 500 error. Show a simple "Open the app / Get it on Google Play" page.

## 5. Task 3: `POST /api/deeplink/deferred/claim`

Public (no auth), rate-limited (e.g. 10/min per IP). The app calls it **once** on first launch after install, only when the user is logged out and the Play referrer gave no code.

Request sent by the app:
```json
{
  "brand": "proactive",
  "platform": "android",
  "os_version": "14",
  "device_model": "Pixel 7",
  "language": "en-IN",
  "timezone": "Asia/Kolkata",
  "screen_w": 412,
  "screen_h": 915,
  "pixel_ratio": 2.6
}
```
Use the client IP from the request (`X-Forwarded-For` / `CF-Connecting-IP` behind a proxy).

Response (existing envelope):
```json
{ "success": true, "message": "", "data": { "code": "ABC123", "click_id": "7f3c..." } }
```
No match:
```json
{ "success": true, "message": "", "data": { "code": null } }
```

Matching:
1. Candidates: same `brand` and `platform`, `claimed_at IS NULL`, `created_at` within the last 24 h, same `ip_prefix`.
2. Score: +3 `os_version`, +2 `timezone`, +2 screen width and height, +1 `language` (prefix match), +1 `pixel_ratio`.
3. Pick the highest score, then the newest. Accept only if score ≥ 3.
4. In one transaction set `claimed_at = now()`, `claimed_via = 'server_match'`.
5. Return at most one code, and only if it is still active.

## 6. Task 4 (optional, recommended): `POST /api/deeplink/attribution`

Public, rate-limited. The app calls it when it gets a code from the Play referrer.
```json
{ "brand": "proactive", "click_id": "7f3c...", "code": "ABC123", "source": "play_referrer" }
```
If the row is unclaimed, set `claimed_at` and `claimed_via`. Response: `{ "success": true, "message": "", "data": null }`.

## 7. Task 5: `referral_clicks` table

```sql
CREATE TABLE referral_clicks (
  id            BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  click_id      CHAR(36)     NOT NULL UNIQUE,
  brand         VARCHAR(50)  NOT NULL,
  code          VARCHAR(64)  NOT NULL,
  platform      ENUM('ios','android','desktop','other') NOT NULL,
  ip            VARCHAR(45)  NOT NULL,
  ip_prefix     VARCHAR(45)  NOT NULL,          -- IPv4 as-is, IPv6 normalised to /64
  user_agent    VARCHAR(512) NULL,
  os_version    VARCHAR(20)  NULL,
  device_family VARCHAR(50)  NULL,
  language      VARCHAR(20)  NULL,
  timezone      VARCHAR(64)  NULL,
  screen_w      SMALLINT     NULL,
  screen_h      SMALLINT     NULL,
  pixel_ratio   DECIMAL(3,1) NULL,
  created_at    DATETIME     NOT NULL,
  claimed_at    DATETIME     NULL,
  claimed_via   ENUM('play_referrer','server_match','clipboard','link') NULL,
  user_id       BIGINT UNSIGNED NULL,
  INDEX idx_match (brand, platform, ip_prefix, created_at),
  INDEX idx_code (code)
);
```
Delete unclaimed rows older than 30 days (scheduled job).

## 8. Task 6: registration API

The app already sends the code in `ib_affiliate_refcode`. When the code came from a link, it also sends:
- `referral_source`: `link`, `play_referrer` or `server_match`
- `referral_click_id`: the click UUID, if known

Please accept both as optional fields. On success, set `referral_clicks.user_id` for that `click_id`.

## 9. Backend testing checklist

- [ ] `curl -sI https://my.pipze.com/.well-known/assetlinks.json` returns `200`, `content-type: application/json` and no `Location` header.
- [ ] `curl -s https://my.pipze.com/.well-known/assetlinks.json` returns the JSON from §3, not HTML.
- [ ] Google validator lists `com.pippro.app`:
  `https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://my.pipze.com&relation=delegate_permission/common.handle_all_urls`
- [ ] `https://my.pipze.com/ref/TEST123` in Android Chrome (app not installed) redirects to Play with `referrer=ref_code%3DTEST123%26click_id%3D...`.
- [ ] A `referral_clicks` row is stored, with timezone and screen data from the enrich call.
- [ ] `https://my.pipze.com/app/x` no longer returns 500.
- [ ] The claim API from the same network within 24 h returns `TEST123`. A second call returns `code: null`.

## 10. Pending items

Mobile → backend:
- [ ] PipPro Play App Signing SHA-256
- [ ] PipPro upload key SHA-256
- [ ] Final generated `assetlinks.json` (from `scripts/generate_well_known.dart`)

Backend → mobile:
- [ ] Confirmation that `assetlinks.json` is live (checklist above)
- [ ] Confirmation that no web-only pages live under `/ref`, `/register`, `/reset-password`, `/verify-email`, `/app`
- [ ] Landing page and claim API live, with any changes to the request/response format
