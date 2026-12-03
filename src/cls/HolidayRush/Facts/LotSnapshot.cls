/// One row per inventory lot, bucketed by expiry as of the business date. Rebuilt by HolidayRush.Facts.Builder;
/// it is the fact table of the BI cube HolidayRushInventory.
Class HolidayRush.Facts.LotSnapshot Extends %Persistent
{

Property LotId As %String;

Property ItemId As %String;

Property LocationId As %String;

Property Quantity As %Numeric;

Property Expiry As %Date;

/// expired | within3Weeks | ok | noExpiry (expired: expiry on or before asOf; within3Weeks: up to 21 days after asOf)
Property Bucket As %String(COLLATION = "EXACT");

/// quantity x unit value, "" when the lot has no unit value (all lots in the CrunchCo dataset).
Property Value As %Numeric;

/// Quantity when the lot has stock, else 0.
Property StockQty As %Numeric;

/// StockQty when the lot is in the within3Weeks bucket (the at-risk quantity), else 0.
Property ExpiringQty As %Numeric;

Index ItemIdx On ItemId;

}
