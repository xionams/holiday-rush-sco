import type { Supplier, SupplierStatus } from "../types";
import { Card, DashboardLink, Empty, Pill, type Tone } from "./Card";
import { num } from "../format";

const TONE: Record<SupplierStatus, Tone> = { red: "red", amber: "amber", green: "green", unknown: "neutral" };
const RANK: Record<SupplierStatus, number> = { red: 0, amber: 1, unknown: 2, green: 3 };

/** Every supplier, worst on-time first, with its overdue purchase order lines. */
export function Suppliers({ suppliers, dashboardLink }: { suppliers: Supplier[]; dashboardLink: string | null }) {
  const sorted = [...suppliers].sort(
    (a, b) => (RANK[a.status] ?? 2) - (RANK[b.status] ?? 2) || (a.onTimePct ?? 101) - (b.onTimePct ?? 101),
  );
  const atRisk = sorted.filter((s) => s.status === "red" || s.status === "amber").length;
  return (
    <Card
      id="suppliers"
      title="Suppliers at risk"
      className="card-suppliers"
      hint="On-time delivery · green ≥ 90%, amber ≥ 75%"
      aside={sorted.length > 0 && <span className="count-note">{atRisk} of {sorted.length} at risk</span>}
      footer={<DashboardLink href={dashboardLink} />}
    >
      {sorted.length === 0 ? (
        <Empty>No supplier deliveries to rate yet.</Empty>
      ) : (
        <ul className="rows table suppliers" aria-label="Suppliers by on-time delivery">
          {sorted.map((s) => (
            <li key={s.supplierId}>
              <span className="name" title={s.supplierId}>
                {s.name}
              </span>
              <span className="bar" aria-hidden="true">
                <span className={`bar-fill fill-${s.status}`} style={{ width: `${Math.max(0, Math.min(100, s.onTimePct ?? 0))}%` }} />
              </span>
              <span className="pct">{s.onTimePct === null ? "–" : `${s.onTimePct.toFixed(1)}%`}</span>
              <span className="status">
                <Pill tone={TONE[s.status] ?? "neutral"}>{s.status}</Pill>
              </span>
              <span className="overdue" title="Purchase order lines past their due date and not complete">
                {s.overduePoLines > 0 ? `${num(s.overduePoLines)} overdue` : "none overdue"}
              </span>
            </li>
          ))}
        </ul>
      )}
    </Card>
  );
}
