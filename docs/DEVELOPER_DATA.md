# Statistics and diagnostic reports

What the app sends, where it lands, and how the developer reads it. The in-app
Privacy Policy (`ios/Mihrab/Features/More/LegalDocuments.swift`) describes the
same thing to users; change both together.

## What arrives

| Data | When | Server route | Kept |
| --- | --- | --- | --- |
| Anonymous daily summary: feature counts, app/iOS version, device model, language, country code, a few settings, accessibility switches | Once a day while **Settings › Privacy › Share anonymous statistics** is on (the default) | `POST /mihrab/v1/analytics` | Daily totals in `mihrab_days/{day}`; install digest with first/last day in `mihrab_installs` |
| System crash and hang reports (MetricKit) | When iOS delivers them, while statistics are on | `POST /mihrab/v1/diagnostics` (`kind: metrickit`) | 90 days in `mihrab_reports` |
| Diagnostic report with the user's note | Only when the user taps **Send to developer** on More › Diagnostics & Support | `POST /mihrab/v1/diagnostics` (`kind: user-report`) | 90 days in `mihrab_reports`; the user gets a reference such as `MH-4F2A91` |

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
