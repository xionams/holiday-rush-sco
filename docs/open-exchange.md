# Open Exchange listing draft

Fill these into the Open Exchange "Add application" form. Every statement below is true of the code in this repository.

## TL;DR

The same text as the README's TL;DR (keep the two identical):

Sam runs the CrunchCo distribution center. Holiday Rush answers the four contest tasks with SCO's own building blocks (cubes, Business KPIs, a dashboard, the interoperability production and SCO Issue Management) and adds **Sam's Morning** at `/sam/`: one page with today's open issues, expiring lots, late suppliers and orders, and warehouse humidity with an Embedded Python forecast. Its REST API documents itself: interactive Swagger UI docs at `/api/holidayrush/v1/docs` (Community Idea DPI-I-767). Install with `docker compose up -d --build` or IPM.

## Form fields

- **Name:** Holiday Rush: Sam's Morning
- **Short description (one line):** Supplier on-time KPI, next-expiring lot API, humidity alerts and a warehouse dashboard on InterSystems Supply Chain Orchestrator, plus a one-page morning screen for the warehouse manager.
- **Long description:**
  Holiday Rush answers the four tasks of the Holiday Rush Supply Chain contest on the SCO Community image (2026.1-1.7.3) with the CrunchCo dataset, and adds "Sam's Morning", a React screen at `/sam/` that shows what the warehouse manager has to do today.
  1. Supplier Performance KPI: an Analytics Cube over purchase-order lines and their shipments, and a Business KPI of on-time delivery per supplier (on time = delivered in full by the purchase order's requested delivery date), with green, amber and red status.
  2. Next-Expiring Lot API: `GET /api/holidayrush/v1/items/{itemId}/next-lot?asOf=`, an IRIS REST API that returns the in-stock lot expiring next, excluding expired lots and lots expiring within 3 weeks. OpenAPI spec included, served at `/api/holidayrush/v1/openapi.json` with interactive Swagger UI docs at `/api/holidayrush/v1/docs` (Community Idea DPI-I-767).
  3. Humidity Alerts: an interoperability production polls Open-Meteo for the warehouse coordinates, a rule opens an episode when two consecutive readings are above 70% and raises one SCO issue per episode in SCO Issue Management; the issue is resolved when humidity drops below 65%. Our own dataset, a real humid week at the warehouse (`data/humid-week.csv`), is replayed at install, so the screen has a history and an open issue from the first minute. An Embedded Python forecast says when humidity will cross the alert line at the current rate.
  4. Warehouse Dashboard: cubes, Business KPIs (expiring inventory, late sales orders, revenue by product) and a DeepSee dashboard.
  Install is `git clone` and `docker compose up -d --build`, or `zpm "load"` into an existing SCO container (`module.xml`); the CrunchCo dataset is fetched from the organizers' template repository during the image build and is not committed.
- **Tags / topics:** InterSystems IRIS, Supply Chain Orchestrator, SCO, Analytics, DeepSee, Business KPI, REST API, Interoperability, Issue Management, Embedded Python, IPM, Docker, React
- **Category:** Analytics / Supply chain (pick the closest in the form)
- **Repository URL:** https://github.com/xionams/holiday-rush-sco
- **Image:** docs/screenshots/sam-morning-1366x768.png (also docs/screenshots/sam-morning-full.png)
- **Video:** placeholder, to be added (demo video of 5 minutes or less)
- **Article:** placeholder (Developer Community article, optional bonus)
- **Version:** to be set by the owner at release (tag `v0.9` exists; `module.xml` says 0.10.0 for the next one)
- **IPM / ZPM module:** `module.xml`, module `holiday-rush-sco` (install steps in the README, "Install with IPM")
- **Install:** `docker compose up -d --build`, then open http://localhost:52773/sam/ (or IPM: see the README)
- **Credentials:** `superuser` / `SYS` (the SCO image asks for a new password at the first portal login)
- **Contest:** InterSystems Holiday Rush Supply Chain programming contest
- **Bonuses claimed:** Docker Container Usage, Embedded Python, Build Your Own Dataset, IPM Package Deployment (proof in the README's Bonus Table). Video, Article, Survey, Online Demo and Find a Bug in SCO are pending.
