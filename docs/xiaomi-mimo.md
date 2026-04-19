# Xiaomi MiMo

Xiaomi MiMo usage monitoring is implemented as a browser-cookie backed web dashboard scrape.

## Source

- Dashboard: `https://platform.xiaomimimo.com/#/console/plan-manage`
- Cookie source: automatic browser import or manual `Cookie:` header
- Environment overrides:
  - `XIAOMI_MIMO_COOKIE`
  - `XIAOMI_MIMO_COOKIE_HEADER`
  - `XIAOMI_MIMO_DASHBOARD_URL`

## What is parsed

- Plan name
- Valid-until text and UTC reset timestamp when present
- Used / total credits
- Used percentage when shown explicitly

## Notes

- Xiaomi MiMo does not currently poll a separate status endpoint.
- The fetcher first tries the offscreen WebKit scrape path on macOS and falls back to raw HTML parsing when needed.
