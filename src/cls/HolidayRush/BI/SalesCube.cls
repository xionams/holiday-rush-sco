/// Sales order cube over HolidayRush.Facts.SOLine (one fact per sales order line). LatePct = late lines / decided
/// lines (open lines not yet due are not counted). Revenue sums line amounts, cancelled lines excluded.
Class HolidayRush.BI.SalesCube Extends %DeepSee.CubeDefinition [ DependsOn = HolidayRush.Facts.SOLine ]
{

Parameter CUBENAME = "HolidayRushSales";

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="HolidayRushSales" displayName="Sales" sourceClass="HolidayRush.Facts.SOLine" countMeasureName="LineCount" bitmapChunkInMemory="false" precompute="0" defaultListing="">
<dimension name="Product" displayName="Product" hasAll="true" allCaption="All Products">
<hierarchy name="H1">
<level name="Product" displayName="Product" sourceProperty="ProductName" />
</hierarchy>
</dimension>
<dimension name="Order" displayName="Sales order" hasAll="true" allCaption="All Orders">
<hierarchy name="H1">
<level name="Order" displayName="Order" sourceProperty="SoId" />
</hierarchy>
</dimension>
<dimension name="PromisedWeek" displayName="Promised Week" sourceProperty="PromisedDate" type="time" hasAll="true" allCaption="All Weeks">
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
<measure name="LateLines" displayName="Late Lines" sourceProperty="IsLate" aggregate="SUM" type="integer" />
<measure name="DaysLate" displayName="Days Late" sourceProperty="DaysLate" aggregate="SUM" type="integer" />
<measure name="Revenue" displayName="Revenue" sourceProperty="RevenueAmount" aggregate="SUM" type="number" />
<calculatedMember name="LatePct" displayName="Late %" dimension="Measures" valueExpression="IIF([Measures].[LinesCounted]=0,&quot;&quot;,ROUND(100*[Measures].[LateLines]/[Measures].[LinesCounted],1))" formatString="#.#" />
</cube>
}

}
