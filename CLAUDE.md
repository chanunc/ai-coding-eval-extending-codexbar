# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Purpose

This is a planning handoff repository for adding Xiaomi MiMo as a token-plan usage provider to the macOS app [steipete/CodexBar](https://github.com/steipete/CodexBar). It contains no runnable code — only the implementation plan and guidance files.

## Starting Point

Read `AGENTS.md` first, then `plan/plan-xiaomi-mimo-provider.md`. The plan is the source of truth; proceed from wherever it left off.

## Implementation Target

The actual Swift/Xcode implementation lives (or will live) at:

```
/Users/chanunc/cc-prjs/codex-bar-xiaomi-provider
```

Clone `steipete/CodexBar` there if it does not exist, keeping `upstream` pointed at `steipete/CodexBar` and `origin` at your fork. All Xiaomi work goes on branch `feat/xiaomi-mimo-provider`.

## Architecture Context

CodexBar uses a **macro-registered provider descriptor pattern**. Adding Xiaomi means:

- One new `case xiaomi` in `UsageProvider` and `IconStyle` enums
- A descriptor with display/toggle/CLI metadata and the dashboard URL (`https://platform.xiaomimimo.com/#/console/plan-manage`)
- Provider-local files under `Sources/CodexBarCore/Providers/Xiaomi/` and `Sources/CodexBar/Providers/Xiaomi/`
- Reuse of existing `CookieHeaderCache` and browser import host APIs — no new host abstractions

v1 scope is **subscription usage monitoring only**: plan name, validity, used/total credits, percent used. No endpoint routing, no API key management.

## Upstream-Safety Rules

- No shared refactors touching MiniMax/Alibaba/OpenRouter providers
- No changes to host API protocols
- Xiaomi-specific helpers stay in the Xiaomi provider folder even when they resemble other providers' code
- Supporting edits outside the provider folder must be additive and minimal (settings plumbing, asset registration, docs)
