# Open Exchange listing draft

Fill these into the Open Exchange "Add application" form. Not yet published; the release waits for the owner (after Dec 7). Every statement below is true of the code in this repository.

- **Name:** Holiday Rush: Sam's Morning
- **Short description (one line):** Supplier on-time KPI, next-expiring lot API, humidity alerts and a warehouse dashboard on InterSystems Supply Chain Orchestrator, plus a one-page morning screen for the warehouse manager.
- **Long description:**
  Holiday Rush answers the four tasks of the Holiday Rush Supply Chain contest on the SCO Community image (2026.1-1.7.3) with the CrunchCo dataset, and adds "Sam's Morning", a React screen at `/sam/` that shows what the warehouse manager has to do today.
  1. Supplier Performance KPI: an Analytics Cube over purchase-order lines and their shipments, and a Business KPI of on-time delivery per supplier (on time = delivered in full by the purchase order's requested delivery date), with green, amber and red status.
  2. Next-Expiring Lot API: `GET /api/holidayrush/v1/items/{itemId}/next-lot?asOf=`, an IRIS REST API that returns the in-stock lot expiring next, excluding expired lots and lots expiring within 3 weeks. OpenAPI spec included.
  3. Humidity Alerts: an interoperability production polls Open-Meteo for the warehouse coordinates, a rule opens an episode when two consecutive readings are above 70% and raises one SCO issue per episode in SCO Issue Management; the issue is resolved when humidity drops below 65%. A recorded demo episode is seeded at install.
  4. Warehouse Dashboard: cubes, Business KPIs (expiring inventory, late sales orders, revenue by product) and a DeepSee dashboard.
  Install is `git clone` and `docker compose up -d --build`; the dataset is fetched from the organizers' template repository during the image build and is not committed.
- **Tags / topics:** InterSystems IRIS, Supply Chain Orchestrator, SCO, Analytics, DeepSee, Business KPI, REST API, Interoperability, Issue Management, Docker, React
- **Category:** Analytics / Supply chain (pick the closest in the form)
- **Repository URL:** https://github.com/xionams/holiday-rush-sco (private until the contest opens on 2026-12-07; make it public before publishing)
- **Image:** docs/screenshots/sam-morning-1366x768.png (also docs/screenshots/sam-morning-full.png)
- **Video:** placeholder, to be added (demo video of 5 minutes or less)
- **Article:** placeholder (Developer Community article, optional bonus)
- **Version:** to be set by the owner at release (no tag exists yet)
- **IPM / ZPM module:** not provided (deferred; no `module.xml`)
- **Install:** `docker compose up -d --build`, then open http://localhost:52773/sam/
- **Credentials:** `superuser` / `SYS` (the SCO image asks for a new password at the first portal login)
- **Contest:** InterSystems Holiday Rush Supply Chain programming contest
- **Bonuses claimed:** none claimed yet; fill in when the bonus list is final.
