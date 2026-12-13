import type { Humidity as HumidityData, HumidityPoint, HumidityTrend, Warehouse } from "../types";
import { Card, DashboardLink, Empty, Pill } from "./Card";
import { dateTimeUtc, timeUtc } from "../format";

/** The last 24 hours as a small line, with the threshold dashed. */
function Trend({ points, threshold }: { points: HumidityPoint[]; threshold: number }) {
  if (points.length < 2) return <p className="trend-empty">24 h trend builds up as readings arrive.</p>;
  const w = 240, h = 52, pad = 3;
  const values = points.map((p) => p.rh);
  const lo = Math.min(...values, threshold) - 5;
  const hi = Math.max(...values, threshold) + 5;
  const x = (i: number) => pad + (i * (w - 2 * pad)) / (points.length - 1);
  const y = (v: number) => pad + ((hi - v) * (h - 2 * pad)) / (hi - lo);
  const line = points.map((p, i) => `${x(i).toFixed(1)},${y(p.rh).toFixed(1)}`).join(" ");
  const label = `Relative humidity from ${timeUtc(points[0].at)} to ${timeUtc(points[points.length - 1].at)} UTC: ${Math.min(...values)}% to ${Math.max(...values)}%, threshold ${threshold}%`;
  return (
    <figure className="trend">
      <svg viewBox={`0 0 ${w} ${h}`} role="img" aria-label={label} preserveAspectRatio="none">
        <line className="trend-threshold" x1={pad} x2={w - pad} y1={y(threshold)} y2={y(threshold)} />
        <polyline className="trend-line" points={line} />
      </svg>
      <figcaption>
        <span>{timeUtc(points[0].at)}</span>
        <span>24 h · dashed = {threshold}%</span>
        <span>{timeUtc(points[points.length - 1].at)}</span>
      </figcaption>
    </figure>
  );
}

/** "Trend (3 h): rising 2%/h, above 70% in about 2.5 h" */
export function forecastText(t: HumidityTrend): string {
  const head = `Trend (${t.windowHours} h): `;
  if (t.ratePerHour === 0) return `${head}steady`;
  const rate = `${t.ratePerHour > 0 ? "rising" : "falling"} ${Math.abs(t.ratePerHour)}%/h`;
  const c = t.crossing;
  return c ? `${head}${rate}, ${c.direction} ${c.threshold}% in about ${c.inHours} h` : `${head}${rate}`;
}

function Reading({ w }: { w: Warehouse }) {
  const over = w.rh > w.threshold;
  return (
    <div className="reading">
      <div className="reading-head">
        <span className="wh-name">{w.name}</span>
        <span className={`tag tag-${w.source}`}>{w.source}</span>
      </div>
      <div className="reading-now">
        <span className={`rh ${over ? "rh-over" : ""}`}>{w.rh}%</span>
        <span className="rh-meta">
          <Pill tone={over ? "red" : "green"}>{over ? "above threshold" : "OK"}</Pill>
          <span>threshold {w.threshold}% RH</span>
          <span>read {dateTimeUtc(w.readAt)}</span>
          {w.openEpisode && <span className="episode">episode open</span>}
        </span>
      </div>
      {w.trend && <p className="forecast">{forecastText(w.trend)}</p>}
      <Trend points={w.trend24h} threshold={w.threshold} />
    </div>
  );
}

/** Current relative humidity per warehouse, from Open-Meteo (live) or the demo stream. */
export function Humidity({ humidity, dashboardLink }: { humidity: HumidityData; dashboardLink: string | null }) {
  return (
    <Card id="humidity" title="Humidity now" className="card-humidity" hint="Open-Meteo, real time (not the business date)" footer={<DashboardLink href={dashboardLink} />}>
      {humidity.sourceStatus === "unavailable" && (
        <p className="notice" role="status">
          Weather source unavailable — showing last readings
        </p>
      )}
      {humidity.warehouses.length === 0 ? (
        <Empty>No humidity readings yet.</Empty>
      ) : (
        humidity.warehouses.map((w) => <Reading key={w.warehouseId} w={w} />)
      )}
    </Card>
  );
}
