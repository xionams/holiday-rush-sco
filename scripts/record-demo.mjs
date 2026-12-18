// Run by scripts/record-demo.sh inside the pinned Playwright image. Records the demo video one segment at a time.
//   node record-demo.mjs login          log in to the portal off camera (state kept in /tmp of the container only)
//   node record-demo.mjs logout         log out of the portal and the dashboard (frees the license units)
//   node record-demo.mjs cards          title and end card PNGs
//   node record-demo.mjs <segment>      record one segment: /work/seg/<segment>.webm and .json
//   node record-demo.mjs srt            demo.srt and youtube.txt from the segment files and /work/durations.txt
// The SuperUser password is read from /pw (mounted from video/.superuser-password); it is never printed or shown.
// Captions are the narration from docs/submission/video-script.md, shortened, in a bar at the bottom of the page.
import { chromium } from "playwright";
import fs from "fs";

const BASE = process.env.BASE ?? "http://localhost:52773";
const WORK = "/work";
const STATE = "/tmp/hr-portal-state.json";
const W = 1600, H = 900; // the video is 1600x900, the page as it is recorded
const SAM = `${BASE}/sam/`;
const DASH = `${BASE}/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard`;
const SQL = `${BASE}/csp/sys/exp/%25CSP.UI.Portal.SQL.Home.zen?$NAMESPACE=SC`;
const NEXTLOT = `${BASE}/api/holidayrush/v1/items/PART002/next-lot?asOf=2026-12-11`;
const REPO = "https://github.com/xionams/holiday-rush-sco";

// Order, chapter titles (YouTube) and the segments themselves.
const ORDER = [
  ["s01-overview", "Sam's question"],
  ["s02-install", "Install: one command"],
  ["s03-summary", "Sam's Morning: the top line"],
  ["s04-actions", "Today's actions: SCO issues"],
  ["s05-atrisk", "Lots at risk"],
  ["s06-usenext", "Use next and the next-lot REST API"],
  ["s07-apidocs", "Interactive API docs"],
  ["s08-suppliers", "Suppliers at risk"],
  ["s09-late", "Late sales orders"],
  ["s10-hum1", "Humidity: live alert rule and SCO issues"],
  ["s11-termA", null],
  ["s12-hum2", null],
  ["s13-termB", null],
  ["s14-hum3", null],
  ["s15-dashboard", "DeepSee dashboard"],
  ["s16-kpis", "SCO Business KPIs"],
  ["s17-dataset", "Our own dataset and the IPM package"],
  ["s18-wrap", "Sam's decision"],
];

// ---------------------------------------------------------------------------------------------------------------
// Page decoration: caption bar, a visible mouse pointer and a highlight ring. Re-applied on every navigation.
const DECORATE = () => {
  const apply = async () => {
    if (!document.body || document.getElementById("hr-cap")) return;
    const st = document.createElement("style");
    st.textContent = `
      #hr-cap{position:fixed;left:0;right:0;bottom:0;z-index:2147483646;background:rgba(16,24,32,.92);color:#fff;
        font:500 27px/1.35 "Segoe UI",Roboto,"Helvetica Neue",Arial,sans-serif;text-align:center;padding:16px 60px 18px;
        letter-spacing:.2px;box-shadow:0 -2px 12px rgba(0,0,0,.25);min-height:37px}
      #hr-cap:empty{display:none}
      #hr-cur{position:fixed;z-index:2147483647;width:28px;height:28px;pointer-events:none;left:-50px;top:-50px;
        transition:none;filter:drop-shadow(1px 2px 2px rgba(0,0,0,.45))}
      #hr-ring{position:fixed;z-index:2147483645;border:4px solid #f2b300;border-radius:10px;pointer-events:none;
        box-shadow:0 0 0 4px rgba(242,179,0,.25);transition:opacity .25s;opacity:0}
      ${location.pathname.startsWith("/sam") ? "body{padding-bottom:120px!important}" : ""}`;
    document.head ? document.head.appendChild(st) : document.body.appendChild(st);
    const cap = document.createElement("div");
    cap.id = "hr-cap";
    const cur = document.createElement("div");
    cur.id = "hr-cur";
    cur.innerHTML = '<svg viewBox="0 0 24 24" width="28" height="28"><path d="M3 2 L3 20 L8 15.5 L11.5 23 L14.5 21.7 L11 14.3 L18 14.3 Z" fill="#fff" stroke="#111" stroke-width="1.4" stroke-linejoin="round"/></svg>';
    const ring = document.createElement("div");
    ring.id = "hr-ring";
    document.documentElement.append(ring, cap, cur); // outside <body>, so a page zoom does not move them
    document.addEventListener("mousemove", (e) => { cur.style.left = e.clientX - 3 + "px"; cur.style.top = e.clientY - 2 + "px"; }, true);
    try {
      const s = await window.hrState();
      cap.textContent = s.cap;
      cur.style.left = s.x - 3 + "px";
      cur.style.top = s.y - 2 + "px";
    } catch (e) {}
  };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", apply);
  else apply();
  window.addEventListener("load", apply);
};

function makeHelpers(page, t0) {
  const st = { cap: "", x: W / 2, y: H / 2 };
  const captions = [];
  const h = {
    st,
    captions,
    now: () => (Date.now() - t0) / 1000,
    wait: (ms) => page.waitForTimeout(ms),
    async decorate() {
      await page.evaluate(`(${DECORATE.toString()})()`);
      await page.waitForFunction(() => document.getElementById("hr-cap"));
      await page.evaluate((s) => {
        document.getElementById("hr-cap").textContent = s.cap;
      }, st);
    },
    // Show a caption line and hold it for `ms`, and then for at least the time to read it (about 16 characters a second).
    async say(text, ms = 0) {
      if (ms) ms = Math.max(ms, text.length * 62);
      st.cap = text;
      captions.push({ t: h.now(), text });
      await page.evaluate((t) => { const c = document.getElementById("hr-cap"); if (c) c.textContent = t; }, text).catch(() => {});
      if (ms) await page.waitForTimeout(ms);
    },
    async move(x, y, steps = 28) {
      await page.mouse.move(x, y, { steps });
      st.x = x; st.y = y;
    },
    async ring(box) {
      await page.evaluate((b) => {
        const r = document.getElementById("hr-ring");
        if (!r) return;
        if (!b) { r.style.opacity = 0; return; }
        Object.assign(r.style, { left: b.x - 8 + "px", top: b.y - 6 + "px", width: b.width + 16 + "px", height: b.height + 12 + "px", opacity: 1 });
      }, box);
    },
    // Move the pointer to an element (or a box) and ring it.
    async point(target, { ring = true, dx = 0.5, dy = 0.5 } = {}) {
      const box = target.x !== undefined ? target : await target.boundingBox();
      if (!box) throw new Error("point: no box");
      await h.ring(null);
      await h.move(box.x + box.width * dx, box.y + box.height * dy);
      if (ring) await h.ring(box);
    },
    async scrollTo(y) {
      await h.ring(null);
      await page.evaluate((y) => window.scrollTo({ top: y, behavior: "smooth" }), y);
      await page.waitForTimeout(1000);
    },
    // Box of the first visible occurrence of a text (in any text node).
    async textBox(str) {
      return page.evaluate((str) => {
        const w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        for (let n; (n = w.nextNode()); ) {
          const i = n.data.indexOf(str);
          if (i < 0) continue;
          const r = document.createRange(); r.setStart(n, i); r.setEnd(n, i + str.length);
          const b = r.getBoundingClientRect();
          if (b.width > 0 && b.height > 0) return { x: b.x, y: b.y, width: b.width, height: b.height };
        }
        return null;
      }, str);
    },
    // Chromium's JSON view: tick "Pretty-print" (a real click) and use a readable size, like zooming the browser.
    async jsonView() {
      await page.addStyleTag({ content: "body{font-size:26px!important;zoom:1} pre{font-size:26px!important;line-height:1.45!important;padding:16px 28px!important}" });
      const cb = page.locator('input[type="checkbox"]').first();
      if (await cb.count()) {
        await h.point(cb, { ring: false });
        await cb.check();
        await page.waitForTimeout(500);
      }
    },
    async goto(url) {
      await page.goto(url, { waitUntil: "networkidle" });
      await h.decorate();
    },
  };
  return h;
}

async function samReady(page) {
  await page.getByRole("heading", { level: 2, name: "Humidity now" }).waitFor();
  await page.waitForFunction(() => document.querySelector("#humidity-title")?.closest("section")?.innerText.includes("%"));
}
const sec = (page, id) => page.locator(`#${id}-title`).locator("xpath=ancestor::section[1]");

async function morning() {
  const r = await fetch(`${BASE}/api/holidayrush/v1/morning`);
  return r.json();
}

// ---------------------------------------------------------------------------------------------------------------
// Terminal and code pages: real command output and real files, in a terminal-styled page.
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const TERM_CSS = `body{margin:0;background:#1d2127;font:20px/1.45 "DejaVu Sans Mono","Liberation Mono",monospace;color:#d8dee6}
  .win{margin:28px 36px;border-radius:10px;background:#0f1216;box-shadow:0 8px 30px rgba(0,0,0,.5);overflow:hidden;height:calc(100vh - 190px)}
  .bar{background:#2a2f37;padding:10px 16px;color:#aab3bf;font:15px sans-serif;display:flex;gap:8px;align-items:center}
  .dot{width:13px;height:13px;border-radius:50%;display:inline-block}
  #out{padding:18px 24px;white-space:pre-wrap;word-break:break-all;overflow:hidden;height:calc(100% - 80px)}
  .p{color:#7ee787}.d{color:#79c0ff}.c{color:#fff}`;
function termPage(title) {
  return `<!DOCTYPE html><html><head><meta charset="utf-8"><title>${esc(title)}</title><style>${TERM_CSS}</style></head><body>
    <div class="win"><div class="bar"><span class="dot" style="background:#ff5f56"></span><span class="dot" style="background:#ffbd2e"></span>
    <span class="dot" style="background:#27c93f"></span><span style="margin-left:12px">${esc(title)}</span></div><div id="out"></div></div></body></html>`;
}
// File format written by record-demo.sh: "PROMPT\t<cwd>\t<cmd>", "CONT\t<line>" (a command's next line), or output.
function parseTerm(file) {
  return fs.readFileSync(file, "utf8").replace(/\n+$/, "").split("\n").map((l) => {
    const p = l.split("\t");
    if (p[0] === "PROMPT") return { kind: "prompt", cwd: p[1], cmd: p.slice(2).join("\t") };
    if (p[0] === "CONT") return { kind: "cont", cmd: p.slice(1).join("\t") };
    return { kind: "out", text: l };
  });
}
async function playTerm(page, h, lines, { typeMs = 32, lineMs = 70, before = {} } = {}) {
  const add = (html) => page.evaluate((x) => { const o = document.getElementById("out"); o.insertAdjacentHTML("beforeend", x); o.scrollTop = o.scrollHeight; }, html);
  for (const l of lines) {
    const hook = Object.keys(before).find((k) => l.cmd?.startsWith(k));
    if (hook) await before[hook]();
    if (l.kind === "prompt" || l.kind === "cont") {
      await add(l.kind === "prompt" ? `<span class="d">${esc(l.cwd)}</span><span class="p">$</span> ` : "> ");
      // Type the command in chunks, like a person typing (quick for long lines).
      const step = l.cmd.length > 60 ? 3 : 1;
      for (let i = 0; i < l.cmd.length; i += step) {
        await add(`<span class="c">${esc(l.cmd.slice(i, i + step))}</span>`);
        await page.waitForTimeout(typeMs);
      }
      await add("\n");
      await page.waitForTimeout(350);
    } else {
      await add(esc(l.text) + "\n");
      await page.waitForTimeout(lineMs);
    }
  }
}
async function codePage(page, h, path, title) {
  const text = fs.readFileSync(`/repo/${path}`, "utf8").replace(/\n$/, "");
  const rows = text.split("\n").map((l, i) => `<div class="r"><span class="n">${i + 1}</span><span class="t">${esc(l) || " "}</span></div>`).join("");
  const css = `body{margin:0;background:#1e1e1e;font:19px/1.5 "DejaVu Sans Mono","Liberation Mono",monospace;color:#d4d4d4}
    .tabs{background:#252526;display:flex}.tab{padding:10px 22px;font:15px sans-serif;color:#fff;background:#1e1e1e;border-top:2px solid #f2b300}
    .crumb{padding:6px 22px;font:14px sans-serif;color:#9da5b4;border-bottom:1px solid #333}
    .r{display:flex;white-space:pre}.n{width:64px;text-align:right;padding-right:22px;color:#6e7681;flex:none}
    .code{padding:8px 0 140px}`;
  await page.setContent(`<!DOCTYPE html><html><head><meta charset="utf-8"><title>${esc(title)}</title><style>${css}</style></head><body>
    <div class="tabs"><div class="tab">${esc(path.split("/").pop())}</div></div><div class="crumb">holiday-rush-sco / ${esc(path)}</div>
    <div class="code">${rows}</div></body></html>`);
  await h.decorate();
}

// ---------------------------------------------------------------------------------------------------------------
const SEGMENTS = {
  async "s01-overview"(page, h) {
    await h.goto(SAM); await samReady(page);
    return async () => {
      await h.say("Monday morning in December. Sam runs the CrunchCo distribution center.", 4200);
      await h.say("Sam has one question: what must I do first today?", 3800);
      await h.say("This is Holiday Rush, built on InterSystems Supply Chain Orchestrator.", 4500);
    };
  },

  async "s02-install"(page, h) {
    await page.setContent(termPage("Terminal"));
    await h.decorate();
    return async () => {
      await h.say("Install is one command. First, clone the repository.");
      await playTerm(page, h, parseTerm(`${WORK}/term/clone.txt`), {
        before: {
          "docker compose ps": async () => {
            await h.wait(1200);
            await h.say("Then docker compose up -d --build: it builds the image and loads the CrunchCo dataset.", 4200);
            await h.say("No manual steps. I built it before recording, because the build takes a few minutes.", 3000);
          },
        },
      });
      await h.wait(3000);
      await h.say("Two containers, both healthy: SCO and the web gateway.", 3200);
    };
  },

  async "s03-summary"(page, h) {
    await h.goto(SAM); await samReady(page);
    const m = await morning();
    const n = m.actions.length;
    return async () => {
      await h.say("This is Sam's Morning. One page.", 2500);
      await h.point(page.locator("p.glance"));
      await h.say(`The top line is the whole day: ${n === 1 ? "one open issue" : `${n} open issues`}, six lots to sell within three days,`, 4200);
      await h.say("two suppliers in the red, late order lines, and high humidity.", 3500);
      await h.point(page.getByText("Friday 11 December 2026"));
      await h.say("The business date is Friday, December 11: the date of the data.", 4000);
    };
  },

  async "s04-actions"(page, h) {
    await h.goto(SAM); await samReady(page);
    const m = await morning();
    const demo = m.actions.find((a) => a.isDemo) ?? m.actions[0];
    return async () => {
      const card = sec(page, "actions");
      await h.point(page.locator("#actions-title"));
      await h.say("First, today's actions: open issues in SCO Issue Management, most severe first.", 4200);
      const link = card.locator(`a[href="${demo.link}"]`);
      await h.point(link);
      await h.say("Here is a humidity issue. It is a real SCO issue, in SCO's own table.", 2600);
      await link.evaluate((a) => a.removeAttribute("target"));
      await h.ring(null);
      await Promise.all([page.waitForLoadState("networkidle"), link.click()]);
      await page.waitForURL(/issues/);
      await h.decorate();
      await h.say("The issue from SCO, as JSON: status open.");
      await h.jsonView();
      await h.point(await h.textBox('"status"'));
      await h.wait(3000);
      await h.ring(null);
      await page.goBack({ waitUntil: "networkidle" });
      await h.decorate();
      await samReady(page);
      await h.point(card.getByText("Also on the list"));
      await h.say("Below it, 'Also on the list': not issues, but things Sam must do today.", 4000);
    };
  },

  async "s05-atrisk"(page, h) {
    await h.goto(SAM); await samReady(page);
    return async () => {
      const card = sec(page, "atrisk");
      await h.point(card.getByText("Expiring within 3 weeks", { exact: false }).first());
      await h.say("Next, lots at risk: these lots expire within three weeks.", 3500);
      await h.point(card.getByText("In 3 days", { exact: false }).first());
      await h.say("Red means one to three days.", 2800);
      await h.point(card.getByText("Tomorrow", { exact: false }).first());
      await h.say("Cranberry granola bars expire tomorrow.", 2800);
      await h.say("Sam must sell, discount or move them today.", 3200);
    };
  },

  async "s06-usenext"(page, h) {
    await h.goto(SAM); await samReady(page);
    return async () => {
      const card = sec(page, "atrisk");
      await h.point(card.getByText("first lot past 3 weeks", { exact: false }).first());
      await h.say("On the right: the next lot to pick for each item.", 3200);
      await h.say("The rule skips expired lots and lots that expire within three weeks.", 3500);
      await h.say("The same rule is a REST API.", 1200);
      await h.ring(null);
      await h.goto(NEXTLOT);
      await page.addStyleTag({ content: "pre{font-size:26px!important;line-height:1.45!important;padding:16px 28px!important}" });
      await h.wait(500);
      await h.say("For item PART002 it skips three lots and returns the lot that expires on January 2.");
      await h.jsonView();
      await h.point(await h.textBox('"within3Weeks"'));
      await h.wait(2600);
      await h.point(await h.textBox('"expiry"'));
      await h.wait(2600);
    };
  },

  async "s07-apidocs"(page, h) {
    await h.goto(`${BASE}/api/holidayrush/v1/docs`);
    await page.locator("#operations-default-nextLot").waitFor();
    return async () => {
      await h.say("And every API is documented: interactive docs, generated from the REST class.", 3600);
      const op = page.locator("#operations-default-nextLot");
      await h.point(op.locator(".opblock-summary"));
      await op.locator(".opblock-summary").click();
      await h.ring(null);
      await h.wait(800);
      await h.say("Try it out on next-lot: item PART002, as of the business date.");
      const item = op.locator('tr[data-param-name="itemId"] input');
      await h.point(item, { ring: false });
      await item.click();
      await item.fill("");
      await item.pressSequentially("PART002", { delay: 90 });
      const asOf = op.locator('tr[data-param-name="asOf"] input');
      await h.point(asOf, { ring: false });
      await asOf.click();
      await asOf.fill("");
      await asOf.pressSequentially("2026-12-11", { delay: 80 });
      const exec = op.getByRole("button", { name: "Execute" });
      await h.point(exec);
      await exec.click();
      await h.ring(null);
      const body = op.locator(".live-responses-table .response-col_description .microlight").first();
      await body.waitFor();
      await h.wait(300);
      const resp = op.locator(".live-responses-table").first();
      const rb = await resp.boundingBox();
      await page.evaluate((y) => window.scrollBy({ top: y, behavior: "smooth" }), rb.y - 160);
      await h.wait(1000);
      await h.say("The live answer: 200, the same lot, expiring January 2.");
      await h.point(body);
      await h.wait(3200);
    };
  },

  async "s08-suppliers"(page, h) {
    await h.goto(SAM); await samReady(page);
    return async () => {
      await h.scrollTo(130);
      const card = sec(page, "suppliers");
      await h.point(page.locator("#suppliers-title"));
      await h.say("Suppliers. On time means the full quantity arrived by the requested date.", 3800);
      await h.point(card.getByText("Prairie Crunch Snacks").locator("xpath=ancestor::li[1]|ancestor::tr[1]").first());
      await h.say("Green is 90% or more. Two suppliers are red: Prairie Crunch and Golden Oven.", 2200);
      await h.point(card.getByText("Golden Oven Bakery").locator("xpath=ancestor::li[1]|ancestor::tr[1]").first());
      await h.wait(1800);
      await h.point(card.getByText("Harvest Hollow Nut Co.").locator("xpath=ancestor::li[1]|ancestor::tr[1]").first());
      await h.say("About 60% on time. Sam will call them this morning.", 3400);
    };
  },

  async "s09-late"(page, h) {
    await h.goto(SAM); await samReady(page);
    await page.evaluate(() => window.scrollTo(0, 130));
    return async () => {
      const card = sec(page, "latesales");
      await h.point(card.getByText("late lines", { exact: false }).first().locator("xpath=.."));
      await h.say("Late sales orders: lines shipped late, or still open after the promised date.", 3800);
      await h.point(card.getByText("Oldest", { exact: false }).first().locator("xpath=following-sibling::*[1]"));
      await h.say("The oldest open ones are at the top. These are the customers Sam must update.", 4200);
    };
  },

  async "s10-hum1"(page, h) {
    await h.goto(SAM); await samReady(page);
    await page.evaluate(() => window.scrollTo(0, 130));
    return async () => {
      const card = sec(page, "humidity");
      await h.point(card);
      await h.say("Humidity. A production polls Open-Meteo every ten minutes.", 3600);
      await h.say("Two readings above 70% open an episode and raise one SCO issue. One below 65% closes it.", 4800);
      await h.point(card.getByText("Trend (3 h)", { exact: false }));
      await h.say("This line is Embedded Python: a least-squares fit over the last three hours,", 3800);
      await h.say("hours until humidity crosses 70%, or drops below 65% while an episode is open.", 4000);
      await h.ring(null);
      await h.say("Let me send a dry reading: 60%.", 1600);
    };
  },

  async "s11-termA"(page, h) {
    await page.setContent(termPage("Terminal"));
    await h.decorate();
    return async () => {
      await h.say("Let me send a dry reading: 60%.");
      await playTerm(page, h, parseTerm(`${WORK}/term/termA.txt`), { typeMs: 14 });
      await h.say("The rule answers 'close': it closes the episode and its issue in SCO.", 3400);
    };
  },

  async "s12-hum2"(page, h) {
    await h.goto(SAM); await samReady(page);
    const m = await morning();
    const live = m.actions.filter((a) => !a.isDemo).length;
    return async () => {
      await h.say("Refresh.", 800);
      await page.keyboard.press("F5");
      await page.waitForLoadState("networkidle");
      await samReady(page);
      await h.point(page.locator("#actions-title"));
      if (live === 0) await h.say("Sam's list is empty: the issue is closed.", 3600);
      else await h.say("The demo issue is gone. The one left is real weather, live from Open-Meteo.", 4200);
      await h.say("Now I replay the humid week. It ends inside an episode.", 2000);
    };
  },

  async "s13-termB"(page, h) {
    await page.setContent(termPage("Terminal"));
    await h.decorate();
    return async () => {
      await h.say("Now I replay the humid week. It ends inside an episode.");
      await playTerm(page, h, parseTerm(`${WORK}/term/termB.txt`), { typeMs: 14 });
      await h.wait(1400);
    };
  },

  async "s14-hum3"(page, h) {
    await h.goto(SAM); await samReady(page);
    return async () => {
      await h.say("Refresh.", 800);
      await page.keyboard.press("F5");
      await page.waitForLoadState("networkidle");
      await samReady(page);
      const m = await morning();
      const demo = m.actions.find((a) => a.isDemo);
      await h.point(demo ? sec(page, "actions").locator(`a[href="${demo.link}"]`) : page.locator("#actions-title"));
      await h.say("So a new SCO issue opens, and it is back on Sam's list.", 3800);
    };
  },

  async "s15-dashboard"(page, h) {
    await page.goto(DASH, { waitUntil: "networkidle" });
    if (await page.locator('input[name="IRISUsername"]').count()) throw new Error("dashboard: not logged in");
    await waitDashboard(page);
    const all = await widgets(page);
    const meters = all.filter((w) => w.type === "meter");
    const rest = all.filter((w) => w.type !== "meter");
    await h.decorate();
    return async () => {
      await h.say("For the full picture: a DeepSee dashboard on SCO cubes.", 3000);
      const labels = ["Expiring stock,", "late orders,", "the worst supplier,", "and humidity now."];
      for (let i = 0; i < meters.length && i < 4; i++) {
        await h.point(meters[i]);
        await h.say(labels[i], 1700);
      }
      const revenue = rest[0], late = rest[rest.length - 1];
      if (revenue) { await h.point(revenue); await h.say("Revenue by product.", 2800); }
      if (late) { await h.point(late); await h.say("And the late orders with the most days late.", 3400); }
      await h.ring(null);
    };
  },

  async "s16-kpis"(page, h) {
    await page.goto(SQL, { waitUntil: "networkidle" });
    if (await page.locator('input[name="IRISUsername"]').count()) throw new Error("sql: not logged in");
    await page.locator("textarea:visible").first().waitFor();
    // Zoom the portal page (like Ctrl and +), so the query and the five rows are readable in the video.
    await page.evaluate(() => { document.body.style.zoom = "1.3"; });
    await page.waitForTimeout(500);
    await h.decorate();
    return async () => {
      await h.say("Every number is also an SCO Business KPI.");
      const ta = page.locator("textarea:visible").first();
      await h.point(ta, { ring: false });
      await ta.click();
      await ta.pressSequentially("SELECT name, label, watchingThreshold, warningThreshold FROM SC_Core_Analytics_KPI.KpiDefinition", { delay: 22 });
      const ex = page.locator('input[type="button"][value="Execute"]:visible').first();
      await h.point(ex);
      await ex.click();
      await h.ring(null);
      const cell = page.getByText("HolidayRushHumidity", { exact: true }).first();
      await cell.waitFor({ timeout: 20000 });
      await h.wait(400);
      const table = cell.locator("xpath=ancestor::table[1]");
      await h.point(table);
      await h.say("Five KPIs, with SCO's own yellow and red thresholds:", 3000);
      await h.say("supplier on time, expiring stock, late orders, revenue by product, humidity.", 4000);
      await h.say("They are visible to every SCO tool, Workbench too.", 3400);
      await h.ring(null);
    };
  },

  async "s17-dataset"(page, h) {
    await codePage(page, h, "data/humid-week.csv", "humid-week.csv");
    return async () => {
      await h.say("The humidity history is our own dataset: a real humid week at this warehouse, from Open-Meteo.", 3000);
      await page.evaluate(() => window.scrollTo({ top: 1500, behavior: "smooth" }));
      await h.wait(2000);
      await h.say("At install it replays through the alert rule.", 2600);
      await codePage(page, h, "module.xml", "module.xml");
      await page.evaluate(() => window.scrollTo(0, 0));
      await h.wait(300);
      await h.point(await h.textBox("<Name>holiday-rush-sco</Name>"));
      await h.say("And the whole app also installs with IPM, from this module file.", 4200);
      await h.ring(null);
    };
  },

  async "s18-wrap"(page, h) {
    await h.goto(SAM); await samReady(page);
    return async () => {
      await h.say("So, Sam's decision: sell or move six lots today, call two suppliers,", 3800);
      await h.say("and move the chocolate to a dry zone. One page, built on SCO. Thank you.", 5200);
    };
  },
};

// DeepSee: wait until every meter has a value and every pivot has rows (as scripts/screenshots.mjs does).
async function waitDashboard(page) {
  for (let i = 0; i < 40; i++) {
    await page.waitForTimeout(1000);
    const s = await page.evaluate(() => {
      const meters = [], pivots = [];
      let err = false;
      for (const c of Object.values(window._zenIndex || {})) {
        if (!c || !c._type) continue;
        if (c._type === "speedometer") meters.push(typeof c.value === "number");
        if (c._type === "pivotTable") { let d = null; try { d = c.getContent(); } catch (e) {} pivots.push(!!(d && d.rowCount > 0)); }
      }
      for (const e of document.querySelectorAll("body *")) if (e.children.length === 0 && /ERROR #\d+/.test(e.textContent)) err = true;
      return { ok: meters.length > 0 && meters.every(Boolean) && pivots.every(Boolean), err };
    });
    if (s.err) throw new Error("dashboard shows an error");
    if (s.ok) break;
  }
  await page.waitForTimeout(1500);
}
// The dashboard's widgets (meters, chart, tables), with their boxes, top to bottom, left to right.
async function widgets(page) {
  return page.evaluate(() => {
    const out = [];
    for (const c of Object.values(window._zenIndex || {})) {
      if (!c || !/^\$widget_\d+$/.test(c.id || "") || !c.getEnclosingDiv) continue;
      const r = c.getEnclosingDiv().getBoundingClientRect();
      if (r.width > 0) out.push({ type: c._type, x: r.x, y: r.y, width: r.width, height: r.height });
    }
    return out.sort((a, b) => a.y - b.y || a.x - b.x);
  });
}

// ---------------------------------------------------------------------------------------------------------------
async function record(name) {
  const browser = await chromium.launch();
  const opts = { viewport: { width: W, height: H }, recordVideo: { dir: `${WORK}/raw/${name}`, size: { width: W, height: H } } };
  if (fs.existsSync(STATE) && ["s15-dashboard", "s16-kpis"].includes(name)) opts.storageState = STATE;
  const ctx = await browser.newContext(opts);
  const page = await ctx.newPage();
  const t0 = Date.now();
  const h = makeHelpers(page, t0);
  await page.exposeFunction("hrState", () => h.st);
  const errors = [];
  page.on("pageerror", (e) => errors.push(String(e)));
  page.on("response", (r) => { if (r.status() >= 500) errors.push(`${r.status()} ${r.url()}`); });
  const run = await SEGMENTS[name](page, h);
  await h.move(h.st.x, h.st.y, 1);
  const offset = h.now();
  await run();
  const end = h.now();
  const video = page.video();
  await ctx.close();
  fs.mkdirSync(`${WORK}/seg`, { recursive: true });
  await video.saveAs(`${WORK}/seg/${name}.webm`);
  await browser.close();
  const caps = h.captions.filter((c) => c.t >= offset - 0.05).map((c) => ({ t: Math.max(0, c.t - offset), text: c.text }));
  // The first caption may have been set during set-up: keep the latest one before the cut, from 0.
  const before = h.captions.filter((c) => c.t < offset - 0.05).pop();
  if (before && !caps.some((c) => c.t < 0.05)) caps.unshift({ t: 0, text: before.text });
  fs.writeFileSync(`${WORK}/seg/${name}.json`, JSON.stringify({ name, offset, duration: end - offset, captions: caps, errors }, null, 1));
  fs.writeFileSync(`${WORK}/seg/${name}.trim`, `${offset.toFixed(3)} ${(end - offset).toFixed(3)}\n`);
  console.log(`${name}: ${(end - offset).toFixed(1)} s, ${caps.length} captions${errors.length ? ", ERRORS: " + errors.join("; ") : ""}`);
  if (errors.length) process.exitCode = 1;
}

async function login() {
  const password = fs.readFileSync("/pw", "utf8").trim();
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: W, height: H } });
  const page = await ctx.newPage();
  for (const url of [SQL, DASH]) {
    await page.goto(url, { waitUntil: "networkidle" });
    if (await page.locator('input[name="IRISUsername"]').count()) {
      await page.locator('input[name="IRISUsername"]').fill("SuperUser");
      await page.locator('input[name="IRISPassword"]').fill(password);
      await Promise.all([page.waitForLoadState("networkidle"), page.locator('input[name="IRISPassword"]').press("Enter")]);
    }
    if (await page.locator('input[name="IRISUsername"], input[name^="IRISNewPassword"]').count()) throw new Error("login failed");
  }
  await ctx.storageState({ path: STATE });
  await browser.close();
  console.log("login: ok (off camera)");
}

async function logout() {
  const browser = await chromium.launch();
  const ctx = await browser.newContext(fs.existsSync(STATE) ? { storageState: STATE } : {});
  const page = await ctx.newPage();
  for (const url of [DASH, SQL]) await page.goto(`${url}&IRISLogout=end`).catch(() => {});
  await browser.close();
  fs.rmSync(STATE, { force: true });
  console.log("logout: done");
}

async function cards() {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: W, height: H } });
  const card = (main, sub) => `<!DOCTYPE html><html><head><meta charset="utf-8"><style>
    body{margin:0;height:100vh;display:flex;flex-direction:column;justify-content:center;align-items:center;background:#f6f4ef;
      font-family:Georgia,"DejaVu Serif",serif;color:#1f5a3f}
    .rule{width:520px;height:3px;background:#a3262a;margin:30px 0}
    h1{font-weight:400;font-size:56px;margin:0;text-align:center}
    p{font:400 30px "Segoe UI",Roboto,"DejaVu Sans",sans-serif;color:#3b4248;margin:0;text-align:center}</style></head>
    <body><h1>${main}</h1><div class="rule"></div><p>${sub}</p></body></html>`;
  await page.setContent(card("Holiday Rush: Sam's Morning, InterSystems SCO", "InterSystems Supply Chain Orchestrator"));
  await page.screenshot({ path: `${WORK}/title.png` });
  await page.setContent(card("github.com/xionams/holiday-rush-sco", "Holiday Rush: Sam's Morning, InterSystems SCO"));
  await page.screenshot({ path: `${WORK}/end.png` });
  await browser.close();
  console.log("cards: ok");
}

function srt() {
  const CARD = 3;
  const dur = Object.fromEntries(fs.readFileSync(`${WORK}/durations.txt`, "utf8").trim().split("\n").map((l) => { const [n, d] = l.split(" "); return [n, +d]; }));
  const ts = (s) => {
    const ms = Math.round(s * 1000);
    const p = (n, w = 2) => String(n).padStart(w, "0");
    return `${p(Math.floor(ms / 3600000))}:${p(Math.floor(ms / 60000) % 60)}:${p(Math.floor(ms / 1000) % 60)},${p(ms % 1000, 3)}`;
  };
  const mmss = (s) => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, "0")}`;
  let at = CARD;
  const cues = [];
  const chapters = [];
  for (const [name, chapter] of ORDER) {
    const seg = JSON.parse(fs.readFileSync(`${WORK}/seg/${name}.json`, "utf8"));
    const d = dur[name];
    if (chapter) chapters.push([chapters.length ? at : 0, chapter]);
    seg.captions.forEach((c, i) => {
      const end = i + 1 < seg.captions.length ? seg.captions[i + 1].t : d;
      if (end - c.t < 0.3) return;
      const last = cues[cues.length - 1];
      if (last && last.text === c.text && Math.abs(last.end - (at + c.t)) < 0.2) last.end = at + Math.min(end, d);
      else cues.push({ start: at + c.t, end: at + Math.min(end, d), text: c.text });
    });
    at += d;
  }
  const total = at + CARD;
  fs.writeFileSync(`${WORK}/demo.srt`, cues.map((c, i) => `${i + 1}\n${ts(c.start)} --> ${ts(c.end)}\n${c.text}\n`).join("\n"));
  const yt = [
    "TITLE",
    "Holiday Rush: Sam's Morning on InterSystems Supply Chain Orchestrator",
    "",
    "DESCRIPTION",
    "Holiday Rush answers one question for Sam, who runs the CrunchCo distribution center in December: what must I do first today?",
    "One page, Sam's Morning, built on InterSystems Supply Chain Orchestrator (SCO): open SCO issues, lots at risk of expiring,",
    "the next lot to pick (also a REST API with interactive docs), suppliers at risk, late sales orders, live humidity alerts",
    "that open and close real SCO issues, a DeepSee dashboard on SCO cubes, and five SCO Business KPIs.",
    "Screen recording of the working app, captions instead of a voice.",
    "",
    `Code and install (one command, docker compose up -d --build): ${REPO}`,
    "",
    "Chapters",
    ...chapters.map(([t, c]) => `${mmss(t)} ${c}`),
    "",
    "TAGS",
    "InterSystems, IRIS, Supply Chain Orchestrator, SCO, supply chain, warehouse, inventory, DeepSee, KPI, REST API, OpenAPI, Embedded Python, Interoperability, Docker, demo",
    "",
  ].join("\n");
  fs.writeFileSync(`${WORK}/youtube.txt`, yt);
  console.log(`srt: ${cues.length} cues, total ${total.toFixed(1)} s (${mmss(total)})`);
}

const mode = process.argv[2];
if (mode === "login") await login();
else if (mode === "logout") await logout();
else if (mode === "cards") await cards();
else if (mode === "srt") srt();
else if (SEGMENTS[mode]) await record(mode);
else { console.error(`unknown mode ${mode}`); process.exit(2); }
