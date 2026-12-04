import type { AtRiskLot, AtRiskTotal, UseNextLot } from "../types";
import { Card, DashboardLink, Empty, Pill, type Tone } from "./Card";
import { inDays, num, shortDate, shortId } from "../format";

interface Props {
  atRisk: AtRiskLot[];
  total: AtRiskTotal;
  useNext: UseNextLot[];
  useNextTotal: number;
  dashboardLink: string | null;
}

function urgency(days: number): { tone: Tone; label: string } {
  if (days <= 3) return { tone: "red", label: "sell now" };
  if (days <= 7) return { tone: "amber", label: "this week" };
  return { tone: "neutral", label: "plan" };
}

const byExpiry = <T extends { daysToExpiry: number; expiry: string }>(a: T, b: T) =>
  a.daysToExpiry - b.daysToExpiry || a.expiry.localeCompare(b.expiry);

/**
 * (a) Lots expiring within 3 weeks: the lots the next-lot rule skips, so Sam must sell, discount or move them now.
 * (b) Per item, the lot the rule picks next.
 */
export function AtRisk({ atRisk, total, useNext, useNextTotal, dashboardLink }: Props) {
  const lots = [...atRisk].sort(byExpiry);
  const next = [...useNext].sort(byExpiry);
  return (
    <Card
      id="atrisk"
      title="At risk / use next"
      hint="Expiring lots are skipped by the picking rule: sell, discount or move them"
      className="card-atrisk"
      aside={total.lots > 0 && <span className="count-note">{num(total.units)} units at risk</span>}
      footer={<DashboardLink href={dashboardLink} />}
    >
      <div className="split">
        <div>
          <h3 id="atrisk-lots">Expiring within 3 weeks</h3>
          {total.lots > 0 && <p className="shown-note">{`${num(lots.length)} of ${num(total.lots)} lots`}</p>}
          {lots.length === 0 ? (
            <Empty>No lots expire within 3 weeks.</Empty>
          ) : (
            <ul className="rows table lots" aria-labelledby="atrisk-lots">
              {lots.map((l) => {
                const u = urgency(l.daysToExpiry);
                return (
                  <li key={l.lotId}>
                    <span className="days">
                      <Pill tone={u.tone} title={u.label}>
                        {inDays(l.daysToExpiry)}
                      </Pill>
                    </span>
                    <span className="name" title={`${l.itemId} · lot ${l.lotId} · ${l.locationId}`}>
                      {l.itemName}
                      <span className="sub"> · lot {shortId(l.lotId)}</span>
                    </span>
                    <span className="qty">{num(l.quantity)}</span>
                    <span className="date">{shortDate(l.expiry)}</span>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
        <div>
          <h3 id="atrisk-next">Use next (first lot past 3 weeks)</h3>
          {useNextTotal > 0 && <p className="shown-note">{`${num(next.length)} of ${num(useNextTotal)} items`}</p>}
          {next.length === 0 ? (
            <Empty>No item has a lot the rule can pick.</Empty>
          ) : (
            <ul className="rows table next" aria-labelledby="atrisk-next">
              {next.map((l) => (
                <li key={`${l.itemId}-${l.lotId}`}>
                  <span className="name" title={`${l.itemId} · lot ${l.lotId}`}>
                    {l.itemName}
                  </span>
                  <span className="lot">lot {shortId(l.lotId)}</span>
                  <span className="date">{shortDate(l.expiry)}</span>
                </li>
              ))}
            </ul>
          )}
        </div>
      </div>
    </Card>
  );
}
