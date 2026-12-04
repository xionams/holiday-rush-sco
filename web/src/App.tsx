import { useEffect, useState } from "react";
import type { Morning } from "./types";
import { longDate, plural } from "./format";
import { followUps } from "./followUps";
import { Actions } from "./sections/Actions";
import { AtRisk } from "./sections/AtRisk";
import { Suppliers } from "./sections/Suppliers";
import { LateSales } from "./sections/LateSales";
import { Humidity } from "./sections/Humidity";

/** Same origin as the page: IRIS serves both /sam/ and the API. */
export const MORNING_URL = "/api/holidayrush/v1/morning";

type State =
  | { status: "loading"; data: Morning | null }
  | { status: "ready"; data: Morning }
  | { status: "error"; message: string };

async function fetchMorning(asOf: string | null, signal: AbortSignal): Promise<Morning> {
  const url = asOf ? `${MORNING_URL}?asOf=${encodeURIComponent(asOf)}` : MORNING_URL;
  const res = await fetch(url, { signal, headers: { Accept: "application/json" } });
  let body: unknown = null;
  try {
    body = await res.json();
  } catch {
    // A non-JSON body (e.g. a gateway error page) falls through to the status text below.
  }
  if (!res.ok) {
    const error = (body as { error?: unknown } | null)?.error;
    throw new Error(typeof error === "string" ? error : `The server answered ${res.status} ${res.statusText}`.trim());
  }
  if (!body || typeof body !== "object" || !("businessDate" in body)) throw new Error("The server's answer is not a morning summary.");
  return body as Morning;
}

/** One sentence that answers "what needs my attention today?". */
function Glance({ m }: { m: Morning }) {
  const parts: string[] = [];
  parts.push(m.actions.length ? plural(m.actions.length, "open issue") : "no open issues");
  const soon = m.atRiskTotal.within3Days.lots;
  if (soon) parts.push(`${plural(soon, "lot")} to sell within 3 days`);
  else if (m.atRiskTotal.lots) parts.push(`${plural(m.atRiskTotal.lots, "lot")} expiring within 3 weeks`);
  const red = m.suppliers.filter((s) => s.status === "red").length;
  if (red) parts.push(`${plural(red, "supplier")} in the red`);
  if (m.lateSales.count) parts.push(`${plural(m.lateSales.count, "late order line")}`);
  const humid = m.humidity.warehouses.filter((w) => w.rh > w.threshold).length;
  if (humid) parts.push(`humidity high at ${plural(humid, "warehouse")}`);
  const text = parts.join(" · ");
  return <p className="glance">Today: {text}.</p>;
}

export default function App() {
  const [asOf, setAsOf] = useState<string | null>(null);
  const [state, setState] = useState<State>({ status: "loading", data: null });

  useEffect(() => {
    const ctrl = new AbortController();
    setState((s) => ({ status: "loading", data: s.status === "error" ? null : s.data }));
    fetchMorning(asOf, ctrl.signal).then(
      (data) => setState({ status: "ready", data }),
      (err: unknown) => {
        if (ctrl.signal.aborted) return;
        setState({ status: "error", message: err instanceof Error ? err.message : String(err) });
      },
    );
    return () => ctrl.abort();
  }, [asOf]);

  const data = state.status === "error" ? null : state.data;
  const date = asOf ?? data?.businessDate ?? "";
  const loading = state.status === "loading";

  return (
    <div className="page">
      <header className="top">
        <div className="greeting">
          <h1>Good morning, Sam</h1>
          {data ? <Glance m={data} /> : <p className="glance">CrunchCo Distribution Center · Holiday Rush</p>}
        </div>
        <div className="when">
          <label htmlFor="asof" className="when-label">
            Business date
          </label>
          <div className="when-row">
            <span className="when-long">{date ? longDate(date) : "—"}</span>
            <input
              id="asof"
              type="date"
              value={date}
              onChange={(e) => e.target.value && setAsOf(e.target.value)}
              aria-describedby="asof-help"
            />
          </div>
          <span id="asof-help" className="when-help">
            {asOf ? (
              <button type="button" className="linkish" onClick={() => setAsOf(null)}>
                Back to the business date
              </button>
            ) : (
              "Stock and orders as of this date; humidity is live"
            )}
          </span>
        </div>
      </header>

      {loading && (
        <p className="loading" role="status">
          Loading the morning summary…
        </p>
      )}
      {state.status === "error" && (
        <div className="error" role="alert">
          <strong>Could not load the morning summary.</strong> {state.message}
        </div>
      )}

      {data && (
        <main className={`grid ${loading ? "is-stale" : ""}`} aria-busy={loading}>
          <Actions actions={data.actions} followUps={followUps(data)} issuesLink={data.links.issues} dashboardLink={data.links.dashboard} />
          <AtRisk atRisk={data.atRisk} total={data.atRiskTotal} useNext={data.useNext} useNextTotal={data.useNextTotal} dashboardLink={data.links.dashboard} />
          <Suppliers suppliers={data.suppliers} dashboardLink={data.links.dashboard} />
          <LateSales lateSales={data.lateSales} dashboardLink={data.links.dashboard} />
          <Humidity humidity={data.humidity} dashboardLink={data.links.dashboard} />
        </main>
      )}

      <footer className="page-foot">
        Holiday Rush on InterSystems Supply Chain Orchestrator · data from <code>{MORNING_URL}</code>
      </footer>
    </div>
  );
}
