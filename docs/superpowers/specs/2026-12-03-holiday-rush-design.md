# Holiday Rush Supply Chain — Contest Entry Design

Date: 2026-12-03
Author: Zion (with Claude)
Status: draft for approval

## 1. Intent and why

Enter the InterSystems Programming Contest "Holiday Rush Supply Chain" (Dec 7–27, 2026) and **win as much prize money as possible**.

- Primary target: **Experts Nomination** (1st $4,000, 2nd $3,000, 3rd $1,500). Experts judge on complexity and usefulness.
- Secondary: **Freshmen Nomination** (assumed eligible: first contest) and **Community Nomination** (votes; driven by visibility: article, video, engagement during voting).
- The judging lens stated by the organizers: *"Would Sam (CrunchCo's warehouse manager) use this on a Monday morning in December?"* Every design choice is checked against that sentence.

### Official tasks (from the contest announcement)

| # | Task (organizers' wording, condensed) | Required technologies |
|---|---|---|
| 1 | Supplier Performance KPI: on-time delivery by supplier, from purchase orders and shipments | Analytics Cube, Business KPI |
| 2 | Next-Expiring Lot API: given an item, return the in-stock lot expiring next, excluding expired lots and lots expiring within 3 weeks | SCO inventory data, IRIS REST API |
| 3 | Humidity Alerts: ingest warehouse humidity from an **external weather source** and raise an issue when humidity is high | Data Integration, Business KPI, Issue Management (SCO's own) |
| 4 | Warehouse Dashboard: key KPIs such as % expiring inventory, late sales orders, revenue by product | Analytics Cube, Business KPI, Dashboard |

Participants may add dashboards, alerts or measures for additional issues. Source: https://community.intersystems.com/post/intersystems-programming-contest-holiday-rush-supply-chain
If the template/dataset (Dec 7) turns out to include its own humidity feed, prefer it over Open-Meteo only if the organizers present it as the intended "external source"; otherwise keep Open-Meteo.

## 2. Strategy (decided)

- **One main submission, polished end to end.** All four tasks, plus a product-grade "Sam's Morning" screen that makes the entry stand out.
- **Checkpoint on Dec 14.** If the main entry is complete, stable and installable from a fresh clone by then, decide whether to (a) spin off a small second submission and/or (b) add an AI assistant layer. If not, all remaining time goes to polishing the main entry.
- Rationale: one strong entry beats two average ones for top Expert places; the checkpoint also leaves a safety margin (family due date late Dec).

## 3. Goals

1. All four contest tasks implemented correctly, using the technologies the organizers list for each.
2. A single "Sam's Morning" web screen that answers "what needs my attention today?" at a glance.
3. **One-command install** on a judge's machine: `git clone` then `docker compose up -d`, nothing else (no API keys, no sign-ups, no Node on the host).
4. Shippable (submittable) state reached by Dec 14; final release by Dec 20.
5. Submission package: README (TL;DR, screenshots, step-by-step install, video link, Bonus Table), demo video (~3 min), Open Exchange listing, Developer Community article (during voting).

## 4. Non-goals

- Multi-tenant, multi-company, auth/roles beyond IRIS defaults.
- Mobile app.
- AI assistant and second submission — only after the Dec 14 checkpoint.
- Re-implementing anything SCO already provides (issue management, data model, BI engine).

## 5. Anti-goals (failure even if it "works")

- Works only on the author's machine.
- Requires an API key, an account, or internet access the judge may not have for the demo to make sense.
- Looks like a tutorial exercise (raw DeepSee pivots only, no story).
- Is, or looks like, a thin wrapper around an existing library (explicit contest rule).
- Misses the Dec 20 deadline because of over-polishing.
- Business rules hidden or ambiguous (e.g. what "on-time" means) — Sam and the judges must see the definitions.

## 6. Constraints

- **Platform:** InterSystems Supply Chain Orchestrator (SCO) Community Edition image, version 2026.1-1.7.3, in Docker.
- **Data:** CrunchCo dataset snapshot dated 2026-12-11, covering 2026-11-20 → 2027-01-31. Organizers' template: `sc-developer-contest-setup` (Open Exchange). Staff confirmed setup scripts should fetch the dataset from the organizers' artifacts (do not commit the dataset).
- **Deadline:** code due 2026-12-20 23:59 ET (= 2026-12-21 06:59 Israel). Treat **Sunday 2026-12-20 evening, Israel time** as the real deadline. Which version gets judged (last Open Exchange release / tag / repo state) is not yet confirmed by organizers → publish an Open Exchange release **and** a git tag, and make no risky changes after.
- **Pre-contest work:** contest opens Dec 7. Until the terms are verified, work before Dec 7 is limited to environment setup and throwaway spikes; the real repo starts Dec 7. (Builder: check the contest terms page and relax this if allowed.)
- **Unknowns until Dec 7:** exact SCO data model of the CrunchCo dataset; list of Technology Bonuses (announced separately). Class/table names below are placeholders to verify.
- **Dev environment:** Omarchy (Arch Linux) machine, always on, running Claude Code; Docker available. Repo on GitHub (public).
- **Schedule assumption (author's call, correctable):** no work planned Friday evening–Saturday (Dec 11–12, Dec 18–19).

## 7. Approaches considered

| Approach | What | Trade-off | Decision |
|---|---|---|---|
| A. SCO-native only | Cubes/KPIs/dashboards in DeepSee, REST in ObjectScript, interoperability production for humidity, SCO issues | Fastest; hits listed technologies exactly. DeepSee UI looks dated → weak on "would Sam use it" | Rejected as final; it is the base layer of B |
| **B. SCO-native + "Sam's Morning" screen** | Everything in A, plus one clean React screen served from IRIS itself | +2–3 days; strongest story and demo; React matches the author's work direction | **Chosen** |
| C. Python-first | Embedded Python / external services as the core | Judges value IRIS-native work; risk of looking like a wrapper; more containers | Rejected |

## 8. Architecture

```
docker compose up -d
└─ iris (FROM SCO CE 2026.1-1.7.3)
   ├─ setup: fetch CrunchCo dataset from organizers' artifacts, load it, compile code, build cubes, start production
   ├─ ObjectScript package  HolidayRush.*   (placeholder name)
   │   ├─ BI      cubes + Business KPIs (tasks 1, 4)
   │   ├─ API     REST dispatch class: /api/holidayrush/v1 (task 2 + summary for UI)
   │   ├─ Interop production: humidity service → rule → SCO issue (task 3)
   │   └─ Tests   %UnitTest
   ├─ DeepSee dashboard(s) (task 4)
   └─ web app /sam  → static React build (multi-stage Docker build; no Node on host)
```

Repo layout (builder may adjust):

```
/src/cls/HolidayRush/...      ObjectScript
/web/                         React + Vite + TypeScript
/tests/                       %UnitTest classes
/docker-compose.yml, /Dockerfile, /iris.script, /module.xml (IPM)
/docs/                        specs, screenshots, article draft
README.md
```

### 8.1 Business date (cross-cutting)

The dataset is a frozen snapshot (2026-12-11). All "today"-relative logic (expiry windows, lateness, "this morning") uses a single configurable **business date**:
- default = dataset snapshot date (2026-12-11), so the demo is meaningful on any day a judge runs it;
- overridable via a setting and via `asOf` query parameters on the API.
The UI shows the business date prominently.

### 8.2 Task 1 — Supplier Performance KPI

- Cube over purchase-order lines joined to their shipments/receipts.
- Measures: lines delivered, lines on time, **on-time %**, average days late.
- Dimensions: supplier, item/product, expected-delivery week.
- **Definition (shown in README and UI):** a PO line is *on time* if its received quantity reached the ordered quantity on or before the PO's expected/promised date. Lines still open past their expected date (as of business date) count as late. Exact field mapping decided after inspecting the data model.
- Business KPI: on-time % per supplier with status thresholds (author's call: green ≥ 90%, amber 75–90%, red < 75%; builder may tune to the data).

### 8.3 Task 2 — Next-Expiring Lot API

`GET /api/holidayrush/v1/items/{itemId}/next-lot?asOf=YYYY-MM-DD`

Rule (FEFO with safety window):
1. Candidate lots = lots of the item with on-hand quantity > 0.
2. Exclude lots with expiry ≤ asOf (expired).
3. Exclude lots with expiry ≤ asOf + 21 days ("expiring within 3 weeks"; author's call: day 21 itself counts as "within", documented in README and API description).
4. Return the lot with the earliest remaining expiry; tie-break by larger quantity, then lot id.

Responses:
- 200 + lot (lot id, item, location, quantity, expiry date, days to expiry).
- 200 + `{"lot": null, "reason": "..."}` when the item exists but no lot qualifies (with counts of excluded lots by reason — useful to Sam).
- 404 for unknown item; 400 for bad date.
- OpenAPI spec included. Unit tests cover every boundary (exactly 21 days, expiry = asOf, zero quantity, multiple locations, ties).

### 8.4 Task 3 — Humidity Alerts

- Source: **Open-Meteo** (free, no API key), relative humidity for the warehouse's coordinates (from SCO location data if present, else configuration).
- Interoperability production:
  - Business Service polls on an interval and stores readings in a persistent class (history for charts/KPI).
  - Rule: humidity above threshold (author's call: 70% RH, configurable) for a sustained period raises **one SCO issue per warehouse per episode** (no duplicates); episode closes/resolves when humidity returns below threshold minus a hysteresis margin.
  - Issue raised through SCO's issue-management mechanism, with severity and a suggested action (e.g. "move items sensitive to humidity").
- **Time base (author's call):** humidity is operational data, so it runs on **real time**, separate from the business date used for stock and orders. The UI labels it "live" with its own timestamp.
- **Demo episode (author's call):** on first startup the setup seeds one recorded humid episode (clearly labeled "demo episode") through the same production path, so an SCO issue exists from the first minute, on a dry day or without internet. Live polling then continues; if the network fails the service logs it and the UI shows "source unavailable". A setting/endpoint can replay the episode again for the video.
- Business KPI: current humidity and hours above threshold in last 24h.

### 8.5 Task 4 — Warehouse Dashboard

- Cubes/KPIs: % of inventory (by quantity and by value if available) expiring within 3 weeks; late sales orders (count and %); revenue by product; plus supplier on-time % from Task 1 and humidity status from Task 3.
- One DeepSee/SCO dashboard combining them (required technologies).

### 8.6 "Sam's Morning" screen (differentiator)

One page at `/sam`, React + Vite + TypeScript, data from a single summary endpoint `GET /api/holidayrush/v1/morning?asOf=`.

Sections, in priority order:
1. **Today's actions** — open SCO issues (humidity, plus later: late-supplier, expiring-stock), sorted by severity.
2. **At risk / use next** — two lists: (a) lots expiring within 3 weeks, i.e. exactly the lots the Task 2 rule *excludes* (Sam must sell, discount or move them now), with quantities; (b) per item, the next lot to use per the Task 2 rule.
3. **Suppliers at risk** — lowest on-time % suppliers and their overdue POs.
4. **Late sales orders** — count and the oldest ones.
5. **Humidity now** — current reading, threshold, small 24h trend.

Each section links to the full DeepSee dashboard or SCO issue view. Visual style: clean, light holiday accent, readable on a laptop at a glance. Exact look is left to the builder (author may review screenshots).

### 8.7 Tier-2 additions (before Dec 14 only if ahead of schedule, otherwise after checkpoint)

- Extra SCO issues: "supplier PO overdue" and "lot will expire before projected sale".
- AI assistant ("what's urgent this morning?") using an LLM or IRIS AI Hub — post-checkpoint decision.

## 9. Quality and testing

- %UnitTest for: lot rule boundaries, on-time definition, humidity episode/dedupe logic, business-date handling.
- **Fresh-clone gate:** before every release, clone into an empty directory on a clean Docker state and run `docker compose up -d`; all URLs in the README must work. This gate blocks the Dec 14 checkpoint and the final release.
- GitHub Actions running the build + unit tests (also likely a Technology Bonus).

## 10. Submission package

- README in English: TL;DR, screenshots, step-by-step install, URLs and default credentials, how each task is met, business definitions, video link, **Bonus Table**.
- Demo video ~3 min, scripted as "Sam's Monday morning".
- Open Exchange app listing + release; git tag `contest-final`.
- During voting (Dec 21–27): Developer Community article, bonus claims that need no code, replies to comments.
- IPM package (`module.xml`) if feasible — common bonus; confirm when the bonus list is published.

## 11. Schedule (Israel time)

| Dates | Work |
|---|---|
| Dec 3–6 | Omarchy machine ready (Docker, Claude Code, always-on); pull SCO image; spike Open-Meteo call and React shell (throwaway) |
| Mon Dec 7–Tue Dec 8 | Repo + template; study data model; business date; Task 2 (API + tests) |
| Tue Dec 8–Wed Dec 9 | Task 1 cube + KPI |
| Thu Dec 10–Fri Dec 11 (morning) | Task 3 production + issues + replay mode |
| Sun Dec 13 | Task 4 cubes/KPIs/dashboard; Sam's Morning v1 |
| **Mon Dec 14** | Fresh-clone gate; **first Open Exchange release**; **checkpoint**: decide tier-2 / AI / second entry |
| Tue Dec 15–Thu Dec 17 | Polish, tier-2 items, tests, CI; start README and video script |
| Fri Dec 18 (morning) | Buffer |
| Sun Dec 20 | README, video, final release + tag (code frozen) |
| Dec 21–27 | Article, bonuses, community engagement |

Early publishing is deliberate: if family events take over, a complete entry is already submitted.

## 12. Left to the builder

- Exact class, table, cube and KPI names after inspecting the dataset.
- Cube design details (fact grain, dimension levels) within the definitions above.
- UI styling and component choices.
- Default thresholds beyond those stated, tuned so the dataset shows a realistic mix of green/amber/red.
- Whether to use SCO's own REST APIs or SQL directly inside the summary endpoint.
