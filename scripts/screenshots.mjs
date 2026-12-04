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

async function dashboard() {
  const page = await browser.newPage({ viewport: { width: 1366, height: 768 } });
  const url = `${BASE}/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard`;
  await page.goto(url, { waitUntil: "networkidle" });
  const user = page.locator('input[name="IRISUsername"]');
  if (await user.count()) {
    await user.fill("superuser");
    await page.locator('input[name="IRISPassword"]').fill("SYS");
    await Promise.all([page.waitForLoadState("networkidle"), page.locator('input[type="submit"], button[type="submit"], #loginButton').first().click()]);
  }
  if (/password change/i.test(await page.title()) || (await page.locator('input[name^="IRISNewPassword"]').count())) {
    console.log("dashboard: SKIPPED, the login asks for a password change (not changed)");
    await page.close();
    return;
  }
  await page.waitForTimeout(8000); // the viewer renders its widgets after load
  await page.screenshot({ path: "/out/dashboard-1366x768.png" });
  console.log("dashboard: saved, title:", await page.title());
  await page.close();
}

try {
  await sam();
  await dashboard();
} finally {
  await browser.close();
}
process.exit(failed ? 1 : 0);
