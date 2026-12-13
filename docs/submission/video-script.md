# Demo video script: "Sam's Monday morning"

Target length: 4 min 50 s (the rule is at most 5 minutes). Contest rule: show the working app, not slides.
The bonus asks for three things. The script shows all three:

- the question Sam starts with: "What must I do first today?"
- what Sam checks: issues, lots, suppliers, orders, humidity, the dashboard, the KPIs
- the decision Sam makes: sell or move 6 lots, call two suppliers, protect the chocolate

Keep sentences short. Read slowly. If a shot runs long, cut a sentence, not the click.

The bonus features are built and in shot 11a: the Embedded Python humidity forecast, our own dataset (a real
humid week at the warehouse) and the IPM package.

---

## Pre-recording checklist

Do these in order, about 30 minutes before you record.

1. **Rebuild from scratch** (the same steps a judge runs):
   ```bash
   cd ~/holiday-rush
   docker compose down -v
   docker compose up -d --build
   docker compose ps          # wait until both containers say "healthy"
   ```
   The demo humidity issue now exists. On a fresh build it is `HR-HUM-5`: the humid week replayed at install
   opens and closes four episodes first (`HR-HUM-1` to `HR-HUM-4`, closed), and the fifth is still open.
2. **Password.** The rebuild resets the login to `superuser` / `SYS`. Open
   http://localhost:52773/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC, log in, and set your new password.
   Do this **before** recording, so no password is on screen.
3. **Warm the pages once.** Open every URL below one time, so the first view on camera is fast.
4. **Browser:**
   - One clean window. Close all other tabs.
   - Hide the bookmarks bar. Turn off password-manager pop-ups for localhost.
   - Zoom 125% on a 1920x1080 screen. Check that Sam's Morning fits on one screen, top to bottom.
     If not, use 110%.
   - Open these tabs in this order:
     1. http://localhost:52773/sam/
     2. http://localhost:52773/api/holidayrush/v1/items/PART002/next-lot?asOf=2026-12-11
     3. http://localhost:52773/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard (logged in)
     4. http://localhost:52773/csp/sys/exp/%25CSP.UI.Portal.SQL.Home.zen?$NAMESPACE=SC (logged in)
5. **Terminal:** font size 18 or more, dark theme, `cd ~/holiday-rush`, screen cleared. Paste the two
   replay commands (shot 9) into a text file so you can copy them.
6. **Close:** Slack, mail, WhatsApp, calendar, system notifications (turn on "Do not disturb"), anything
   that can make a sound.
7. **Live weather.** Humidity is real-time Open-Meteo data for Harrisburg, PA. If the real air is above
   70% for two readings in a row, a second, **live** humidity issue can appear. That is fine. Say:
   "This one is real weather."
8. Microphone test: record 10 seconds, play it back.

---

## Shot list

| # | Time | Screen and click | Narration |
|---|---|---|---|
| 1 | 0:00-0:20 | Tab 1, Sam's Morning, full page. Do not click. | "It is Monday morning in December. Sam runs the CrunchCo distribution center. Sam has one question: what must I do first today? This is Holiday Rush. It is built on InterSystems Supply Chain Orchestrator." |
| 2 | 0:20-0:45 | Terminal. Type `git clone https://github.com/xionams/holiday-rush-sco.git`, then `cd holiday-rush-sco`, then `docker compose up -d --build`. Cut. Then show `docker compose ps` with two healthy containers. | "Install is one command. Docker Compose builds the image. It loads the CrunchCo dataset and sets everything up. No manual steps. I built it before recording, because the build takes a few minutes." |
| 3 | 0:45-1:05 | Back to Tab 1. Point the mouse at the summary line under "Good morning, Sam". Then at the business date, top right. | "This is Sam's Morning. One page. The top line is the whole day: one open issue, six lots to sell within three days, two suppliers in the red, late order lines, and high humidity. The business date is Friday, December 11. That is the date of the data." |
| 4 | 1:05-1:30 | "Today's actions" card. Hover the issue "High humidity at CrunchCo Distribution Center". Click it. The issue JSON opens. Show `status: open`. Go back. | "First, today's actions. These are open issues in SCO Issue Management, most severe first. Here is a humidity issue. It is a real SCO issue, in SCO's own table. Below it, 'Also on the list': things that are not issues, but need Sam today." |
| 5 | 1:30-1:55 | "At risk / use next" card, left column "Expiring within 3 weeks". Point at the red "TOMORROW" and "IN 3 DAYS" tags. | "Next, lots at risk. These lots expire within three weeks. Red means one to three days. Cranberry granola bars expire tomorrow. Sam must sell, discount or move them today." |
| 6 | 1:55-2:20 | Right column "Use next". Then Tab 2, the next-lot API JSON. Point at `lot.expiry` and `excluded.within3Weeks: 3`. Back to Tab 1. | "On the right: the next lot to pick for each item. The rule skips expired lots and lots that expire within three weeks. The same rule is a REST API. For item PART002 it skips three lots and returns the lot that expires on January 2." |
| 7 | 2:20-2:45 | "Suppliers at risk" card. Point at Prairie Crunch Snacks and Golden Oven Bakery (red), then Harvest Hollow (90.0%, green). | "Suppliers. On time means the full quantity arrived by the requested date. Green is 90% or more. Two suppliers are red: Prairie Crunch and Golden Oven. About 60% on time. Sam will call them this morning." |
| 8 | 2:45-3:05 | "Late sales orders" card. Point at the big number, then the "Oldest" list. | "Late sales orders. Lines shipped late, or still open after the promised date. The oldest open ones are at the top. These are the customers Sam must update." |
| 9 | 3:05-3:45 | "Humidity now" card. Then the terminal. Paste command A (below). Output: `close`. Back to Tab 1, press F5: the issue is gone from "Today's actions". Terminal: paste command B. Tab 1, F5: a new humidity issue is back. | "Humidity. An interoperability production polls Open-Meteo every ten minutes. Two readings above 70% open an episode and raise one SCO issue. One reading below 65% closes it. Let me send a dry reading: 60%. The rule closes the issue in SCO. Refresh. Sam's list is empty. Now I replay the humid week. It ends inside an episode, so a new issue opens." |
| 10 | 3:45-4:15 | Tab 3, the DeepSee dashboard. Point at the four meters left to right, then the revenue bar chart, then the late-orders table. | "For the full picture, there is a DeepSee dashboard on SCO cubes. Expiring stock, late orders, the worst supplier, and humidity now. Revenue by product. And the late orders with the most days late." |
| 11 | 4:15-4:40 | Tab 4, SQL page. Run `SELECT name, label, watchingThreshold, warningThreshold FROM SC_Core_Analytics_KPI.KpiDefinition`. Five rows appear. | "Every number is also an SCO Business KPI. Five KPIs, with SCO's own yellow and red thresholds: supplier on time, expiring stock, late orders, revenue by product, and humidity. They are visible to every SCO tool, Workbench too." |
| 11a | (take 20 s from shots 8 and 10) | Tab 1, "Humidity now" card: point at the line "Trend (3 h): ..." under the reading. Then the editor: `data/humid-week.csv` (scroll once), then `module.xml`. | "The line under the humidity reading is Embedded Python: a least-squares fit over the last three hours, telling Sam how many hours until humidity crosses 70%, or drops below 65% if an episode is open. The humidity history is our own dataset: a real humid week at this warehouse, from Open-Meteo. At install it replays through the alert rule. And the whole app also installs with IPM, from this module file." |
| 12 | 4:40-4:50 | Back to Tab 1, full page. Do not click. **Wrap-up, 10 seconds.** | "So, Sam's decision: sell or move six lots today, call two suppliers, and move the chocolate to a dry zone. One page, built on SCO. Thank you." |

### Shot 9 commands (copy and paste)

Command A, a dry reading that closes the demo episode and its SCO issue (prints `close`):

```bash
docker compose exec -T sco iris session IRIS -U SC <<'EOS'
write ##class(HolidayRush.Humidity.Rule).Evaluate("LOC-WARE-001", 60, ##class(HolidayRush.Humidity.Reading).NowUtc(), 1, .sc),!
halt
EOS
```

Command B, replay the humid week (deletes the old demo readings and the closed demo issues, replays `data/humid-week.csv`, and ends with a new open episode and a new open SCO issue):

```bash
docker compose exec -T sco iris session IRIS -U SC <<'EOS'
write $system.Status.IsOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1)),!
halt
EOS
```

Both were run on 2026-12-13 against the running stack: A printed `close` and SCO showed `HR-HUM-1 closed manual "Humidity back to 60% (below 65%)"`; B printed `1` and `/morning` listed a new open issue `HR-HUM-2`. The new issue id depends on how many episodes exist, so do not say the id out loud.

If you need a second take, run command B once. It leaves one open demo issue, as after install.

---

## After recording

- Watch it once. Check the length is 5:00 or less.
- Upload to YouTube (Public or Unlisted). Title: "Holiday Rush: Sam's Morning on InterSystems Supply Chain Orchestrator".
- In the description, put the repo link https://github.com/xionams/holiday-rush-sco.
- Send the YouTube link back, for the README Bonus Table and the Open Exchange "YouTube URL" field.
