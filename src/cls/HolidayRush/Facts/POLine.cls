/// One row per purchase order line, classified as of the business date. Rebuilt by HolidayRush.Facts.Builder;
/// it is the fact table of the BI cube HolidayRushSupplierDelivery.
Class HolidayRush.Facts.POLine Extends %Persistent
{

Property PoId As %String;

Property LineId As %String;

Property SupplierId As %String;

Property SupplierName As %String;

Property ItemId As %String;

Property ExpectedDate As %Date;

/// onTime | late | openLate | open (see HolidayRush.Timeliness)
Property Status As %String(COLLATION = "EXACT");

Property DaysLate As %Integer;

Property IsOnTime As %Boolean;

/// 1 when the line is decided: everything except "open".
Property IsCounted As %Boolean;

Index SupplierIdx On SupplierId;

Storage Default
{
<Data name="POLineDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>PoId</Value>
</Value>
<Value name="3">
<Value>LineId</Value>
</Value>
<Value name="4">
<Value>SupplierId</Value>
</Value>
<Value name="5">
<Value>SupplierName</Value>
</Value>
<Value name="6">
<Value>ItemId</Value>
</Value>
<Value name="7">
<Value>ExpectedDate</Value>
</Value>
<Value name="8">
<Value>Status</Value>
</Value>
<Value name="9">
<Value>DaysLate</Value>
</Value>
<Value name="10">
<Value>IsOnTime</Value>
</Value>
<Value name="11">
<Value>IsCounted</Value>
</Value>
</Data>
<DataLocation>^HolidayRush.Facts.POLineD</DataLocation>
<DefaultData>POLineDefaultData</DefaultData>
<IdLocation>^HolidayRush.Facts.POLineD</IdLocation>
<IndexLocation>^HolidayRush.Facts.POLineI</IndexLocation>
<StreamLocation>^HolidayRush.Facts.POLineS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
