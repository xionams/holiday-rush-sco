// Run by scripts/screenshots.sh inside the Playwright image. Writes PNGs to /out and prints what it checked.
import { chromium } from "playwright";

const BASE = process.env.BASE ?? "http://localhost:52773";
const browser = await chromium.launch();
let failed = false;

async function sam() {
  const page = await browser.newPage({ viewport: { width: 1366, height: 768 } });
  const external = [];
  const errors = [];
  page.on("request", (r) => {
    const u = new URL(r.url());
    if (!["localhost", "127.0.0.1"].includes(u.hostname) && u.protocol !== "data:") external.push(r.url());
  });
  page.on("console", (m) => m.type() === "error" && errors.push(m.text()));
  page.on("pageerror", (e) => errors.push(String(e)));
  await page.goto(`${BASE}/sam/`, { waitUntil: "networkidle" });
  await page.getByRole("heading", { level: 2, name: "Humidity now" }).waitFor();
  const fold = await page.evaluate(() =>
    ["actions", "atrisk", "suppliers", "latesales", "humidity"].map((id) => {
      const r = document.getElementById(`${id}-title`).closest("section").getBoundingClientRect();
      return `${id}: top ${Math.round(r.top)} bottom ${Math.round(r.bottom)}`;
    }),
  );
  console.log("section boxes at 1366x768:", fold.join("; "));
  const atriskBottom = await page.evaluate(() => document.getElementById("atrisk-title").closest("section").getBoundingClientRect().bottom);
  if (atriskBottom > 768) { console.log(`FAIL: At risk ends at ${atriskBottom}px, below the fold`); failed = true; }
  await page.screenshot({ path: "/out/sam-morning-1366x768.png" });
  await page.screenshot({ path: "/out/sam-morning-full.png", fullPage: true });
  console.log("external requests:", external.length ? external : "none");
  console.log("console errors:", errors.length ? errors : "none");
  if (external.length || errors.length) failed = true;
  await page.close();
}

// The DeepSee dashboard, logged in as SuperUser with the password from HR_SU_PASSWORD (never stored here).
// Without HR_SU_PASSWORD it is skipped. Checks: no error banner, every meter has a numeric value, every
// pivot (chart or table) has data rows. Logs out at the end, so the session does not hold a license unit.
async function dashboard() {
  const password = process.env.HR_SU_PASSWORD;
  if (!password) {
    console.log("dashboard: SKIPPED, HR_SU_PASSWORD is not set");
    return;
  }
  const page = await browser.newPage({ viewport: { width: 1366, height: 1000 } });
  const url = `${BASE}/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard`;
  try {
    await page.goto(url, { waitUntil: "networkidle" });
    if (await page.locator('input[name="IRISUsername"]').count()) {
      await page.locator('input[name="IRISUsername"]').fill(process.env.HR_SU_USER ?? "SuperUser");
      await page.locator('input[name="IRISPassword"]').fill(password);
      await Promise.all([page.waitForLoadState("networkidle"), page.locator('input[name="IRISPassword"]').press("Enter")]);
    }
    if ((await page.locator('input[name="IRISUsername"]').count()) || (await page.locator('input[name^="IRISNewPassword"]').count())) {
      console.log("FAIL: dashboard login did not go through (wrong password, or a password change is required)");
      failed = true;
      return;
    }
    // The viewer fills its widgets after load.
    let state;
    for (let i = 0; i < 30; i++) {
      await page.waitForTimeout(1000);
      state = await page.evaluate(() => {
        const out = { meters: [], pivots: [], errors: [] };
        for (const c of Object.values(window._zenIndex || {})) {
          if (!c || !c._type) continue;
          if (c._type === "speedometer") out.meters.push({ label: c.label, value: c.value });
          if (c._type === "pivotTable") {
            let d = null;
            try { d = c.getContent(); } catch (e) {}
            out.pivots.push({ id: c.id, rows: d ? d.rowCount : 0, cell: d && d.cells ? d.cells[0] : "" });
          }
        }
        for (const e of document.querySelectorAll("body *")) {
          if (e.children.length === 0 && /ERROR #\d+/.test(e.textContent)) out.errors.push(e.textContent.trim().slice(0, 200));
        }
        return out;
      });
      const ready = state.meters.length && state.meters.every((m) => typeof m.value === "number") &&
        state.pivots.every((p) => p.rows > 0 && p.cell !== "");
      if (ready || state.errors.length) break;
    }
    await page.screenshot({ path: "/out/warehouse-dashboard.png" });
    console.log("dashboard meters:", state.meters.map((m) => `${m.label} = ${m.value}`).join("; "));
    console.log("dashboard pivots:", state.pivots.map((p) => `${p.id} rows ${p.rows}`).join("; "));
    console.log("dashboard errors:", state.errors.length ? state.errors : "none");
    const bad = state.errors.length || !state.meters.length || state.meters.some((m) => typeof m.value !== "number") ||
      state.pivots.some((p) => !(p.rows > 0) || p.cell === "");
    if (bad) { console.log("FAIL: the dashboard shows an error, a meter without a value or a widget without data"); failed = true; }
  } finally {
    await page.goto(`${url}&IRISLogout=end`).catch(() => {});
    await page.close();
  }
}

try {
  await sam();
  await dashboard();
} finally {
  await browser.close();
}
process.exit(failed ? 1 : 0);
