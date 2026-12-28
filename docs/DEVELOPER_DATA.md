# Statistics and diagnostic reports

What the app sends, where it lands, and how the developer reads it. The in-app
Privacy Policy (`content/data/legal/privacy.*.md`, built by `content/data/build_legal.py`)
states the same thing to users; change both together.

## What arrives

| Data | When | Server route | Kept |
| --- | --- | --- | --- |
| Anonymous daily summary: feature counts, app/iOS version, device model, language, country code, a few settings, accessibility switches | Once a day while **Settings › Privacy › Share anonymous statistics** is on (the default) | `POST /mihrab/v1/analytics` | Daily totals in `mihrab_days/{day}`; per install digest in `mihrab_installs`: model, iOS and app version, language, country, first and last day |
| System crash and hang reports (MetricKit) | When iOS delivers them, while statistics are on | `POST /mihrab/v1/diagnostics` (`kind: metrickit`) | In `mihrab_reports` until erased |
| Diagnostic report with the user's note | Only when the user taps **Send to developer** on More › Diagnostics & Support | `POST /mihrab/v1/diagnostics` (`kind: user-report`) | In `mihrab_reports` until erased; the user gets a reference such as `MH-4F2A91` |
| Notification token, language, country | When notifications are allowed and the build is signed for push | `POST /mihrab/v1/push/register` | `mihrab_push`, until erased or refused by Apple |

**Erasing.** Settings › Delete all my data calls `POST /mihrab/v1/privacy/erase`, which removes the
install's record, notification token and reports; if there is no connection the app asks again at
the next launch. Reports carry an `expiresAt` 90 days ahead, but nothing is deleted by it unless a
TTL policy is switched on for that field in Firestore, so the policy promises no fixed period.

The random install ID is replaced on the server by an HMAC digest; coordinates are
never in the statistics, and the diagnostic report rounds them to two decimals.

## Reading it

Open `https://<server>/mihrab/admin` in a browser. The page asks for the Basir client
token (the value whose SHA-256 is `BASIR_CLIENT_TOKEN_HASH` on the server), keeps it only
in that browser tab, and shows:

- active installs, opens and new installs per day, with 7/30/90-day ranges;
- breakdowns by app version, iOS version, device, language, country, calculation
  method, reciter, adhan sound and accessibility settings;
- feature use (`event.*` counters, e.g. `screen_qibla`, `recitation_play`,
  `recitation_error`, `misbaha_count`);
- the latest reports; enter a reference (`MH-…`) to open one in full.

The same data is available as JSON with the header `X-Basir-Client-Token`:

```
GET /mihrab/admin/stats?days=30
GET /mihrab/admin/reports?limit=50
GET /mihrab/admin/reports/MH-4F2A91
```

## Reading a diagnostic report

- `checks`: what the app itself flagged (times, notifications, location, content, server, storage, crashes).
- `settings` and `prayerTimes`: reproduce a time complaint with the same method, Asr school,
  high-latitude rule and rounded location.
- `notifications.next`: the next scheduled alerts; an empty list with permission granted
  means scheduling failed.
- `content`: Quran database version and verification, installed translations, reciters.
- `server`: reachability and latency from the user's network.
- `systemReports`: MetricKit crash and hang payloads (symbolicate with the build's dSYM).
- `events`: the app's own event log across launches (last 400); `log`: this run's system log.
