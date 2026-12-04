// Formatting helpers. Dates from the API are calendar dates (YYYY-MM-DD) or UTC date-times; they are formatted in
// UTC by hand so the screen reads the same in every browser time zone and locale.

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const MONTHS_LONG = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const DAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];

function parts(iso: string): Date | null {
  const d = new Date(/^\d{4}-\d{2}-\d{2}$/.test(iso) ? `${iso}T00:00:00Z` : iso.replace(" ", "T"));
  return Number.isNaN(d.getTime()) ? null : d;
}

/** "Friday 11 December 2026" */
export function longDate(iso: string): string {
  const d = parts(iso);
  if (!d) return iso;
  return `${DAYS[d.getUTCDay()]} ${d.getUTCDate()} ${MONTHS_LONG[d.getUTCMonth()]} ${d.getUTCFullYear()}`;
}

/** "14 Dec" */
export function shortDate(iso: string): string {
  const d = parts(iso);
  return d ? `${d.getUTCDate()} ${MONTHS[d.getUTCMonth()]}` : iso;
}

/** "4 Dec, 00:05 UTC" */
export function dateTimeUtc(iso: string): string {
  const d = parts(iso);
  if (!d) return iso;
  const hh = String(d.getUTCHours()).padStart(2, "0");
  const mm = String(d.getUTCMinutes()).padStart(2, "0");
  return `${shortDate(iso)}, ${hh}:${mm} UTC`;
}

/** "00:05" (UTC) */
export function timeUtc(iso: string): string {
  const d = parts(iso);
  return d ? `${String(d.getUTCHours()).padStart(2, "0")}:${String(d.getUTCMinutes()).padStart(2, "0")}` : "";
}

const NUM = new Intl.NumberFormat("en-US");
export const num = (n: number) => NUM.format(n);

export const plural = (n: number, one: string, many = `${one}s`) => `${num(n)} ${n === 1 ? one : many}`;

/** "tomorrow", "in 3 days" */
export function inDays(n: number): string {
  if (n <= 0) return "today";
  return n === 1 ? "tomorrow" : `in ${n} days`;
}

/** The first block of a UUID-like id, enough to find it on a shelf label. */
export const shortId = (id: string) => (id.length > 12 && id.includes("-") ? id.split("-")[0] : id);
