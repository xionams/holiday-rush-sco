/// One row per sales order line, classified as of the business date. Rebuilt by HolidayRush.Facts.Builder;
/// it is the fact table of the BI cube HolidayRushSales.
Class HolidayRush.Facts.SOLine Extends %Persistent
{

Property SoId As %String;

Property LineId As %String;

Property ItemId As %String;

Property ProductName As %String;

Property Amount As %Numeric;

/// Amount, or 0 for a cancelled line: cancelled lines earn no revenue.
Property RevenueAmount As %Numeric;

Property PromisedDate As %Date;

/// onTime | late | openLate | open (see HolidayRush.Timeliness)
Property Status As %String(COLLATION = "EXACT");

Property DaysLate As %Integer;

/// 1 when late or openLate.
Property IsLate As %Boolean;

/// 1 when the line is decided: everything except "open".
Property IsCounted As %Boolean;

Index ItemIdx On ItemId;

}
