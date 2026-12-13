// The payload of GET /api/holidayrush/v1/morning (docs/openapi.yaml, schema Morning).

export type Severity = "high" | "medium" | "low";
export type SupplierStatus = "green" | "amber" | "red" | "unknown";

export interface Action {
  issueId: string;
  title: string;
  severity: Severity;
  /** UTC date-time. */
  createdAt: string;
  /** Host-relative URL of the issue (JSON). */
  link: string;
  isDemo: boolean;
}

export interface AtRiskLot {
  lotId: string;
  itemId: string;
  itemName: string;
  locationId: string;
  quantity: number;
  /** YYYY-MM-DD */
  expiry: string;
  daysToExpiry: number;
}

export interface UseNextLot {
  itemId: string;
  itemName: string;
  lotId: string;
  expiry: string;
  daysToExpiry: number;
}

/** Every lot in the 3-week window (atRisk lists only the first 10). */
export interface AtRiskTotal {
  lots: number;
  units: number;
  /** The lots expiring within 3 days. lastExpiry is YYYY-MM-DD, or null when there is none. */
  within3Days: { lots: number; units: number; lastExpiry: string | null };
}

export interface Supplier {
  supplierId: string;
  name: string;
  onTimePct: number | null;
  status: SupplierStatus;
  overduePoLines: number;
}

export interface LateLine {
  soId: string;
  productName: string;
  promisedDate: string;
  daysLate: number;
  /** openLate: still not fully shipped past the promised date; late: shipped after it. */
  status: "openLate" | "late";
}

export interface LateSales {
  count: number;
  pct: number;
  oldest: LateLine[];
}

export interface HumidityPoint {
  at: string;
  rh: number;
}

/** Embedded Python forecast over the last windowHours of readings (HolidayRush.Humidity.Trend). */
export interface HumidityTrend {
  ratePerHour: number;
  points: number;
  windowHours: number;
  /** Rising toward the episode threshold (above) or, with an episode open, falling toward the closing one (below); null if none within 24 h. */
  crossing: { threshold: number; direction: "above" | "below"; inHours: number } | null;
}

export interface Warehouse {
  warehouseId: string;
  name: string;
  rh: number;
  readAt: string;
  source: "live" | "demo";
  threshold: number;
  trend24h: HumidityPoint[];
  openEpisode: boolean;
  /** null when there is too little data. */
  trend: HumidityTrend | null;
}

export interface Humidity {
  /** "ok", "unavailable", or "unknown" when no poll has run. */
  sourceStatus: string;
  warehouses: Warehouse[];
}

export interface Links {
  dashboard: string;
  issues: string | null;
}

export interface Morning {
  businessDate: string;
  actions: Action[];
  atRisk: AtRiskLot[];
  atRiskTotal: AtRiskTotal;
  useNext: UseNextLot[];
  /** Items that have a lot to use next (useNext lists only the first 10). */
  useNextTotal: number;
  suppliers: Supplier[];
  lateSales: LateSales;
  humidity: Humidity;
  links: Links;
}
