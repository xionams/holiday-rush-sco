import type { Morning } from "./types";
import { num, plural, shortDate } from "./format";

export interface FollowUp {
  text: string;
  /** Anchor of the section that shows the detail. */
  href: string;
}

/**
 * Things to do today that are not SCO issues, read off the summary: the most urgent lots, the worst suppliers and the
 * oldest order line still open past its promised date. At most four, most urgent first.
 */
export function followUps(m: Morning): FollowUp[] {
  const out: FollowUp[] = [];
  const soon = m.atRiskTotal.within3Days;
  if (soon.lots && soon.lastExpiry) {
    out.push({ text: `Sell, discount or move ${plural(soon.lots, "lot")} (${num(soon.units)} units) expiring by ${shortDate(soon.lastExpiry)}`, href: "#atrisk" });
  }
  for (const w of m.humidity.warehouses.filter((w) => w.rh > w.threshold)) {
    out.push({ text: `Humidity ${w.rh}% at ${w.name}: protect sensitive stock`, href: "#humidity" });
  }
  const red = m.suppliers.filter((s) => s.status === "red" && s.overduePoLines > 0).sort((a, b) => b.overduePoLines - a.overduePoLines);
  for (const s of red.slice(0, 2)) {
    out.push({ text: `Chase ${s.name}: ${plural(s.overduePoLines, "overdue PO line")}, ${s.onTimePct?.toFixed(1) ?? "–"}% on time`, href: "#suppliers" });
  }
  // Only a line still waiting is something to chase; one that shipped late is history.
  const oldest = m.lateSales.oldest.find((l) => l.status === "openLate");
  if (oldest) {
    out.push({ text: `Oldest late order: ${oldest.productName}, ${plural(oldest.daysLate, "day")} late`, href: "#latesales" });
  }
  return out.slice(0, 4);
}
