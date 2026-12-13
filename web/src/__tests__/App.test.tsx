import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor, within } from "@testing-library/react";
import App from "../App";
import fixture from "../fixtures/morning.json";
import type { Morning } from "../types";

const API = "/api/holidayrush/v1/morning";

function payload(change: (m: Morning) => void = () => {}): Morning {
  const m = structuredClone(fixture) as Morning;
  change(m);
  return m;
}

function respond(body: unknown, status = 200) {
  return Promise.resolve(new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } }));
}

let fetchMock: ReturnType<typeof vi.fn>;

function serve(m: Morning) {
  fetchMock.mockImplementation(() => respond(m));
}

beforeEach(() => {
  fetchMock = vi.fn();
  vi.stubGlobal("fetch", fetchMock);
});

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

async function loaded() {
  await screen.findByRole("heading", { level: 1, name: /good morning, sam/i });
  await waitFor(() => expect(screen.queryByText(/loading/i)).toBeNull());
}

describe("Sam's Morning", () => {
  it("renders all five section headings, in priority order", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    const names = screen.getAllByRole("heading", { level: 2 }).map((h) => h.textContent);
    expect(names).toEqual(["Today's actions", "At risk / use next", "Suppliers at risk", "Late sales orders", "Humidity now"]);
  });

  it("first fetches the summary for the business date, with no asOf", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    expect(fetchMock).toHaveBeenCalledWith(API, expect.anything());
  });

  it('says "Weather source unavailable" when sourceStatus is "unavailable"', async () => {
    serve(payload((m) => (m.humidity.sourceStatus = "unavailable")));
    render(<App />);
    await loaded();
    expect(screen.getByText("Weather source unavailable — showing last readings")).toBeTruthy();
  });

  it("marks the humidity reading live with its readAt, or demo", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    const card = screen.getByRole("region", { name: "Humidity now" });
    expect(within(card).getByText("live")).toBeTruthy();
    expect(within(card).getByText(/read .*00:00 UTC/i)).toBeTruthy();
    cleanup();
    serve(payload((m) => (m.humidity.warehouses[0].source = "demo")));
    render(<App />);
    await loaded();
    expect(within(screen.getByRole("region", { name: "Humidity now" })).getByText("demo")).toBeTruthy();
  });

  it("prints the humidity trend forecast under the reading", async () => {
    serve(
      payload((m) => {
        m.humidity.warehouses[0].trend = { ratePerHour: 2, points: 13, windowHours: 3, crossing: { threshold: 70, direction: "above", inHours: 2.5 } };
      }),
    );
    render(<App />);
    await loaded();
    const card = screen.getByRole("region", { name: "Humidity now" });
    expect(within(card).getByText("Trend (3 h): rising 2%/h, above 70% in about 2.5 h")).toBeTruthy();
    cleanup();
    serve(
      payload((m) => {
        m.humidity.warehouses[0].trend = { ratePerHour: -2.1, points: 4, windowHours: 3, crossing: { threshold: 65, direction: "below", inHours: 7.1 } };
      }),
    );
    render(<App />);
    await loaded();
    expect(within(screen.getByRole("region", { name: "Humidity now" })).getByText("Trend (3 h): falling 2.1%/h, below 65% in about 7.1 h")).toBeTruthy();
    cleanup();
    serve(
      payload((m) => {
        m.humidity.warehouses[0].trend = { ratePerHour: 0, points: 4, windowHours: 3, crossing: null };
      }),
    );
    render(<App />);
    await loaded();
    expect(within(screen.getByRole("region", { name: "Humidity now" })).getByText("Trend (3 h): steady")).toBeTruthy();
  });

  it("shows no forecast when the trend is null", async () => {
    serve(payload((m) => (m.humidity.warehouses[0].trend = null)));
    render(<App />);
    await loaded();
    expect(within(screen.getByRole("region", { name: "Humidity now" })).queryByText(/^Trend \(/)).toBeNull();
  });

  it("shows an at-risk lot with daysToExpiry 3 before one with 10", async () => {
    serve(
      payload((m) => {
        const base = m.atRisk[0];
        m.atRisk = [
          { ...base, lotId: "LOT-TEN", itemName: "Ten Day Fudge", daysToExpiry: 10, expiry: "2026-12-21" },
          { ...base, lotId: "LOT-THREE", itemName: "Three Day Toffee", daysToExpiry: 3, expiry: "2026-12-14" },
        ];
      }),
    );
    render(<App />);
    await loaded();
    const list = screen.getByRole("list", { name: /expiring within 3 weeks/i });
    const rows = within(list).getAllByRole("listitem").map((li) => li.textContent ?? "");
    expect(rows[0]).toContain("Three Day Toffee");
    expect(rows[1]).toContain("Ten Day Fudge");
  });

  it("changing the date refetches with asOf=2026-12-15", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    serve(payload((m) => (m.businessDate = "2026-12-15")));
    fireEvent.change(screen.getByLabelText(/business date/i), { target: { value: "2026-12-15" } });
    await waitFor(() => expect(fetchMock).toHaveBeenLastCalledWith(`${API}?asOf=2026-12-15`, expect.anything()));
    await waitFor(() => expect((screen.getByLabelText(/business date/i) as HTMLInputElement).value).toBe("2026-12-15"));
  });

  it("shows the API's error text when the request is rejected", async () => {
    fetchMock.mockImplementation(() => respond({ error: "invalid asOf, expected YYYY-MM-DD" }, 400));
    render(<App />);
    expect(await screen.findByRole("alert")).toHaveProperty("textContent", expect.stringContaining("invalid asOf, expected YYYY-MM-DD"));
  });

  it("shows a loading state before the data arrives", async () => {
    fetchMock.mockImplementation(() => new Promise(() => {}));
    render(<App />);
    expect(await screen.findByText(/loading/i)).toBeTruthy();
  });

  it("shows an empty state in every section when there is no data", async () => {
    serve(
      payload((m) => {
        m.actions = [];
        m.atRisk = [];
        m.atRiskTotal = { lots: 0, units: 0, within3Days: { lots: 0, units: 0, lastExpiry: null } };
        m.useNext = [];
        m.useNextTotal = 0;
        m.suppliers = [];
        m.lateSales = { count: 0, pct: 0, oldest: [] };
        m.humidity.warehouses = [];
      }),
    );
    render(<App />);
    await loaded();
    for (const name of ["Today's actions", "At risk / use next", "Suppliers at risk", "Late sales orders", "Humidity now"]) {
      const region = screen.getByRole("region", { name });
      expect(within(region).getAllByText(/^no |nothing/i).length).toBeGreaterThan(0);
    }
  });

  it("tags demo issues and hides a null issues link", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    const actions = screen.getByRole("region", { name: "Today's actions" });
    expect(within(actions).getByText("demo episode")).toBeTruthy();
    expect(screen.queryByRole("link", { name: /all issues/i })).toBeNull();
    expect(screen.getAllByRole("link", { name: /dashboard/i })[0].getAttribute("href")).toBe(fixture.links.dashboard);
  });

  it("adds follow-ups derived from the data under the open issues", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    const list = within(screen.getByRole("region", { name: "Today's actions" })).getByRole("list", { name: /also on the list/i });
    const items = within(list).getAllByRole("listitem").map((li) => li.textContent ?? "");
    expect(items[0]).toContain(`${fixture.atRiskTotal.within3Days.lots} lots`);
    const worst = fixture.suppliers.find((s) => s.status === "red")!;
    expect(items.some((t) => t.includes(worst.name))).toBe(true);
    expect(within(list).getAllByRole("link")[0].getAttribute("href")).toBe("#atrisk");
  });

  it("shows the at-risk totals for the whole window, not only the listed lots", async () => {
    serve(
      payload((m) => {
        m.atRiskTotal = { lots: 54, units: 64569, within3Days: { lots: 12, units: 20345, lastExpiry: "2026-12-14" } };
        m.useNextTotal = 18;
      }),
    );
    render(<App />);
    await loaded();
    const card = screen.getByRole("region", { name: "At risk / use next" });
    expect(within(card).getByText("64,569 units at risk")).toBeTruthy();
    expect(within(card).getByText(`${fixture.atRisk.length} of 54 lots`)).toBeTruthy();
    expect(within(card).getByText(`${fixture.useNext.length} of 18 items`)).toBeTruthy();
    expect(screen.getByText(/^Today: .*12 lots to sell within 3 days/)).toBeTruthy();
    const list = within(screen.getByRole("region", { name: "Today's actions" })).getByRole("list", { name: /also on the list/i });
    expect(within(list).getAllByRole("listitem")[0].textContent).toContain("12 lots (20,345 units) expiring by");
  });

  it("bases the oldest-late-order follow-up only on lines still open past their date", async () => {
    serve(
      payload((m) => {
        m.lateSales.oldest = [
          { soId: "SO-SHIPPED", productName: "Shipped Late Shortbread", promisedDate: "2026-11-20", daysLate: 9, status: "late" },
          { soId: "SO-OPEN", productName: "Still Waiting Stollen", promisedDate: "2026-12-01", daysLate: 4, status: "openLate" },
        ];
      }),
    );
    render(<App />);
    await loaded();
    const list = within(screen.getByRole("region", { name: "Today's actions" })).getByRole("list", { name: /also on the list/i });
    const items = within(list).getAllByRole("listitem").map((li) => li.textContent ?? "");
    expect(items.some((t) => t.includes("Still Waiting Stollen"))).toBe(true);
    expect(items.some((t) => t.includes("Shipped Late Shortbread"))).toBe(false);
    cleanup();
    serve(payload((m) => (m.lateSales.oldest = m.lateSales.oldest.map((l) => ({ ...l, status: "late" as const })))));
    render(<App />);
    await loaded();
    const list2 = within(screen.getByRole("region", { name: "Today's actions" })).getByRole("list", { name: /also on the list/i });
    expect(within(list2).queryByText(/oldest late order/i)).toBeNull();
  });

  it("gives supplier status a text label, not only a colour", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    const suppliers = screen.getByRole("region", { name: "Suppliers at risk" });
    expect(within(suppliers).getAllByText(/^(red|amber|green)$/i).length).toBeGreaterThan(0);
  });
});
