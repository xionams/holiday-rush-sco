import type { LateSales as LateSalesData } from "../types";
import { Card, DashboardLink, Empty } from "./Card";
import { num, shortDate, shortId } from "../format";

/** How many sales order lines are late, and the oldest ones. */
export function LateSales({ lateSales, dashboardLink }: { lateSales: LateSalesData; dashboardLink: string | null }) {
  const { count, pct, oldest } = lateSales;
  return (
    <Card id="latesales" title="Late sales orders" hint="Lines shipped late or open past the promised date" footer={<DashboardLink href={dashboardLink} />}>
      {count === 0 ? (
        <Empty>No late sales orders.</Empty>
      ) : (
        <>
          <p className="big-stat">
            <strong>{num(count)}</strong> late lines
            <span className="sub"> · {pct.toFixed(1)}% of decided lines</span>
          </p>
          <h3 id="latesales-oldest">Oldest (still open first)</h3>
          <ul className="rows table late" aria-labelledby="latesales-oldest">
            {oldest.map((o, i) => (
              <li key={`${o.soId}-${o.productName}-${i}`}>
                <span className="name" title={`Sales order ${o.soId}`}>
                  {o.productName}
                  <span className="sub">
                    {" "}
                    · SO {shortId(o.soId)} · {o.status === "openLate" ? "still open" : "shipped late"}
                  </span>
                </span>
                <span className="date" title="Promised date">
                  {shortDate(o.promisedDate)}
                </span>
                <span className="late-days">{o.daysLate} d late</span>
              </li>
            ))}
          </ul>
        </>
      )}
    </Card>
  );
}
