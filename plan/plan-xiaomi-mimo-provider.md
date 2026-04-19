# Add Xiaomi MiMo Token Plan Provider With Minimal Upstream Drift

## Summary
- Clone upstream `steipete/CodexBar` into this workspace as the base, add `upstream` remote, and do all Xiaomi work on a single topic branch so future rebases stay clean.
- Implement Xiaomi as one new additive provider, following the current macro-registered descriptor pattern and avoiding shared-architecture refactors in v1.
- Scope v1 to subscription usage monitoring only: authenticated Xiaomi web session via browser/manual cookies, showing plan name, expiry, used/total credits, and percent used from the Token Plan dashboard at `https://platform.xiaomimimo.com/#/console/plan-manage`.
- Do not add endpoint-profile management or general OpenAI/Anthropic request routing in this fork; the screenshot’s dedicated API key and base URLs are treated as informational only for now.

## Implementation Changes
- Clone and branch:
  - Clone `main` from `steipete/CodexBar` into `/Users/chanunc/cc-prjs/codex-bar-xiaomi-provider`.
  - Keep `origin` pointed at your fork and `upstream` pointed at `steipete/CodexBar`.
  - Create one topic branch, e.g. `feat/xiaomi-mimo-provider`.
- Core provider registration:
  - Add `case xiaomi` to `UsageProvider` and `case xiaomi` to `IconStyle`.
  - Add Xiaomi metadata through a new descriptor with:
    - `displayName`: `Xiaomi MiMo`
    - `toggleTitle`: `Show Xiaomi MiMo usage`
    - `cliName`: `xiaomi-mimo`
    - `defaultEnabled`: `false`
    - `supportsCredits`: `false`
    - `browserCookieOrder`: default browser order
    - `dashboardURL`: `https://platform.xiaomimimo.com/#/console/plan-manage`
    - `subscriptionDashboardURL`: same as dashboard URL if the UI uses that separately
    - no status polling in v1
  - Add provider branding asset/color without touching other providers.
- Provider-local core files under `Sources/CodexBarCore/Providers/Xiaomi/`:
  - `XiaomiProviderDescriptor.swift`
  - `XiaomiUsageFetcher.swift`
  - `XiaomiUsageSnapshot.swift`
  - `XiaomiSettingsReader.swift`
  - `XiaomiCookieImporter.swift`
  - `XiaomiParser.swift`
- Fetch strategy design:
  - Expose only `.auto` and `.web` source modes in v1.
  - Use one web fetch strategy:
    - manual cookie header if configured
    - cached cookie header if available
    - automatic browser cookie import otherwise
  - Reuse existing cookie-cache behavior (`CookieHeaderCache`) and existing browser import host APIs; do not introduce new host abstractions.
  - Primary fetch mechanism should be the existing WebView scrape path against the Xiaomi plan page because the console appears to be a JS-rendered SPA.
  - Parser extracts:
    - plan/tier name, e.g. `Standard`
    - validity timestamp, e.g. `Valid until 2026-05-17 23:59 (UTC)`
    - used credits
    - total credits
    - used percent
  - Map to `UsageSnapshot` as:
    - `primary.usedPercent` from used/total or explicit percent text
    - `primary.resetsAt` from parsed validity timestamp
    - `primary.resetDescription` from the validity text when precise date parsing is partial
    - `secondary`: `nil`
    - identity/plan fields only if the page exposes them clearly and provider-local parsing can do so without leaking cross-provider identity
  - If rendered DOM scraping fails, fallback inside `XiaomiUsageFetcher` to raw HTML parsing of the same page before surfacing an error.
  - Treat missing/expired session as a provider-local auth error; do not fall back to unrelated auth modes.
- Provider UI/settings under `Sources/CodexBar/Providers/Xiaomi/`:
  - Add `XiaomiProviderImplementation.swift`.
  - Settings surface only:
    - cookie source picker: `Automatic` or `Manual`
    - secure manual cookie header field
    - action link: `Open Token Plan`
  - Do not add API key, base URL, or region settings in v1.
- Supporting edits outside the provider folder should stay additive and minimal:
  - settings snapshot/config plumbing only for Xiaomi cookie source/manual cookie storage
  - provider icon asset registration
  - docs entry in `docs/providers.md`
  - provider-specific doc `docs/xiaomi-mimo.md`
- Upstream-safety rules:
  - No shared refactors for token-plan providers in this change.
  - No changes to host API protocols.
  - No behavioral edits to MiniMax/Alibaba/OpenRouter providers.
  - Any helper that is Xiaomi-specific stays under the Xiaomi provider folder even if it resembles MiniMax code.

## Public Interfaces / Types
- Add new public enum case: `UsageProvider.xiaomi`.
- Add new icon enum case: `IconStyle.xiaomi`.
- Add one new provider descriptor registered via the existing macro registry.
- Add Xiaomi-specific settings snapshot/config keys for:
  - cookie source
  - manual cookie header
- No new generic provider host APIs, no new global shared protocol requirements, and no changes to existing provider interfaces.

## Test Plan
- Unit tests for Xiaomi parser:
  - parse plan name, expiry, used/total credits, percent from saved dashboard fixture
  - parse percent when only used/total exists
  - reject fixture with no defensible usage numbers instead of fabricating `0%`
- Strategy tests:
  - manual cookie path selected when configured
  - cached-cookie path preferred before browser import
  - auto mode reports unavailable when no cookies/manual header exist
  - expired/invalid cookie clears cache and retries browser import once
- Snapshot mapping tests:
  - correct `usedPercent`
  - correct `resetsAt` parsing from UTC timestamp
  - graceful fallback to `resetDescription` when date parsing is incomplete
- UI/settings smoke checks:
  - Xiaomi row appears in Providers settings
  - picker/field visibility works
  - dashboard link opens correct URL
- Manual validation after implementation:
  1. logged-in Xiaomi session in browser with automatic cookie import
  2. manual pasted cookie header
  3. stale/invalid cookie behavior and user-facing error
  4. rebase against latest upstream `main` to confirm additive patch still applies cleanly

## Assumptions
- v1 is for CodexBar usage monitoring, not for configuring Codex/OpenAI client traffic through Xiaomi endpoints.
- A logged-in Xiaomi web session exists in at least one supported browser, or the user can paste a manual cookie header.
- The Xiaomi plan page continues exposing plan/usage data in rendered DOM consistent with the screenshot; if Xiaomi hides it behind an XHR later, that API discovery stays encapsulated in `XiaomiUsageFetcher` without changing the provider contract.
- Future upstream compatibility is prioritized over deduplicating MiniMax/Alibaba-style cookie logic in this first pass.
