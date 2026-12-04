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

export interface Warehouse {
  warehouseId: string;
  name: string;
  rh: number;
  readAt: string;
  source: "live" | "demo";
  threshold: number;
  trend24h: HumidityPoint[];
  openEpisode: boolean;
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
  useNext: UseNextLot[];
  suppliers: Supplier[];
  lateSales: LateSales;
  humidity: Humidity;
  links: Links;
}
