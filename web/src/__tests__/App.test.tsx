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
        m.useNext = [];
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
    const soon = fixture.atRisk.filter((l) => l.daysToExpiry <= 3).length;
    expect(items[0]).toContain(`${soon} lots`);
    const worst = fixture.suppliers.find((s) => s.status === "red")!;
    expect(items.some((t) => t.includes(worst.name))).toBe(true);
    expect(within(list).getAllByRole("link")[0].getAttribute("href")).toBe("#atrisk");
  });

  it("gives supplier status a text label, not only a colour", async () => {
    serve(payload());
    render(<App />);
    await loaded();
    const suppliers = screen.getByRole("region", { name: "Suppliers at risk" });
    expect(within(suppliers).getAllByText(/^(red|amber|green)$/i).length).toBeGreaterThan(0);
  });
});
