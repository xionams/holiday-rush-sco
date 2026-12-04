import type { Morning } from "./types";
import { num, plural, shortDate } from "./format";

export interface FollowUp {
  text: string;
  /** Anchor of the section that shows the detail. */
  href: string;
}

/**
 * Things to do today that are not SCO issues, read off the summary: the most urgent lots, the worst suppliers and the
 * oldest late order. At most four, most urgent first.
 */
export function followUps(m: Morning): FollowUp[] {
  const out: FollowUp[] = [];
  const soon = m.atRisk.filter((l) => l.daysToExpiry <= 3);
  if (soon.length) {
    const units = soon.reduce((s, l) => s + l.quantity, 0);
    const last = soon.reduce((d, l) => (l.expiry > d ? l.expiry : d), soon[0].expiry);
    out.push({ text: `Sell, discount or move ${plural(soon.length, "lot")} (${num(units)} units) expiring by ${shortDate(last)}`, href: "#atrisk" });
  }
  for (const w of m.humidity.warehouses.filter((w) => w.rh > w.threshold)) {
    out.push({ text: `Humidity ${w.rh}% at ${w.name}: protect sensitive stock`, href: "#humidity" });
  }
  const red = m.suppliers.filter((s) => s.status === "red" && s.overduePoLines > 0).sort((a, b) => b.overduePoLines - a.overduePoLines);
  for (const s of red.slice(0, 2)) {
    out.push({ text: `Chase ${s.name}: ${plural(s.overduePoLines, "overdue PO line")}, ${s.onTimePct?.toFixed(1) ?? "–"}% on time`, href: "#suppliers" });
  }
  const oldest = m.lateSales.oldest[0];
  if (oldest) {
    out.push({ text: `Oldest late order: ${oldest.productName}, ${plural(oldest.daysLate, "day")} late`, href: "#latesales" });
  }
  return out.slice(0, 4);
}
