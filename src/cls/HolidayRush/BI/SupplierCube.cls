/// Supplier delivery performance cube over HolidayRush.Facts.POLine (one fact per PO line).
/// OnTimePct = on-time lines / decided lines (open lines that are not yet due are not counted).
Class HolidayRush.BI.SupplierCube Extends %DeepSee.CubeDefinition [ DependsOn = HolidayRush.Facts.POLine ]
{

Parameter CUBENAME = "HolidayRushSupplierDelivery";

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="HolidayRushSupplierDelivery" displayName="Supplier Delivery" sourceClass="HolidayRush.Facts.POLine" countMeasureName="LineCount" bitmapChunkInMemory="false" precompute="0" defaultListing="">
<dimension name="Supplier" displayName="Supplier" hasAll="true" allCaption="All Suppliers">
<hierarchy name="H1">
<level name="Supplier" displayName="Supplier" sourceProperty="SupplierName" />
</hierarchy>
</dimension>
<dimension name="Item" displayName="Item" hasAll="true" allCaption="All Items">
<hierarchy name="H1">
<level name="Item" displayName="Item" sourceProperty="ItemId" />
</hierarchy>
</dimension>
<dimension name="ExpectedWeek" displayName="Expected Week" sourceProperty="ExpectedDate" type="time" hasAll="true" allCaption="All Weeks">
<hierarchy name="H1">
<level name="Year" displayName="Year" timeFunction="Year" />
<level name="Week" displayName="Week" timeFunction="WeekYear" />
</hierarchy>
</dimension>
<dimension name="Status" displayName="Status" hasAll="true" allCaption="All Statuses">
<hierarchy name="H1">
<level name="Status" displayName="Status" sourceProperty="Status" />
</hierarchy>
</dimension>
<measure name="LinesCounted" displayName="Lines Counted" sourceProperty="IsCounted" aggregate="SUM" type="integer" />
<measure name="LinesOnTime" displayName="Lines On Time" sourceProperty="IsOnTime" aggregate="SUM" type="integer" />
<measure name="DaysLateTotal" displayName="Days Late Total" sourceProperty="DaysLate" aggregate="SUM" type="integer" hidden="true" />
<calculatedMember name="OnTimePct" displayName="On-Time %" dimension="Measures" valueExpression="IIF([Measures].[LinesCounted]=0,&quot;&quot;,ROUND(100*[Measures].[LinesOnTime]/[Measures].[LinesCounted],1))" formatString="#.#" />
<calculatedMember name="LatePct" displayName="Late %" dimension="Measures" valueExpression="IIF([Measures].[LinesCounted]=0,&quot;&quot;,ROUND(100-100*[Measures].[LinesOnTime]/[Measures].[LinesCounted],1))" formatString="#.#" />
<calculatedMember name="AvgDaysLate" displayName="Avg Days Late" dimension="Measures" valueExpression="IIF([Measures].[LinesCounted]=0,&quot;&quot;,ROUND([Measures].[DaysLateTotal]/[Measures].[LinesCounted],1))" formatString="#.#" />
</cube>
}

}
