/// Inventory cube over HolidayRush.Facts.LotSnapshot (one fact per lot). ExpiringPct = quantity in the
/// within3Weeks bucket / quantity of lots with stock, by quantity only (the dataset has no inventory value).
Class HolidayRush.BI.InventoryCube Extends %DeepSee.CubeDefinition [ DependsOn = HolidayRush.Facts.LotSnapshot ]
{

Parameter CUBENAME = "HolidayRushInventory";

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="HolidayRushInventory" displayName="Inventory" sourceClass="HolidayRush.Facts.LotSnapshot" countMeasureName="LotCount" bitmapChunkInMemory="false" precompute="0" defaultListing="">
<dimension name="Item" displayName="Item" hasAll="true" allCaption="All Items">
<hierarchy name="H1">
<level name="Item" displayName="Item" sourceProperty="ItemId" />
</hierarchy>
</dimension>
<dimension name="Location" displayName="Location" hasAll="true" allCaption="All Locations">
<hierarchy name="H1">
<level name="Location" displayName="Location" sourceProperty="LocationId" />
</hierarchy>
</dimension>
<dimension name="Bucket" displayName="Expiry bucket" hasAll="true" allCaption="All Buckets">
<hierarchy name="H1">
<level name="Bucket" displayName="Bucket" sourceProperty="Bucket" />
</hierarchy>
</dimension>
<dimension name="Lot" displayName="Lot" hasAll="true" allCaption="All Lots">
<hierarchy name="H1">
<level name="Lot" displayName="Lot" sourceExpression="%source.LotId_&quot; (&quot;_%source.ItemId_&quot;, expires &quot;_$select(%source.Expiry=&quot;&quot;:&quot;never&quot;,1:$zdate(%source.Expiry,3))_&quot;)&quot;" />
</hierarchy>
</dimension>
<measure name="StockQty" displayName="Quantity on hand" sourceProperty="StockQty" aggregate="SUM" type="number" />
<measure name="ExpiringQty" displayName="Quantity expiring within 3 weeks" sourceProperty="ExpiringQty" aggregate="SUM" type="number" />
<calculatedMember name="ExpiringPct" displayName="Expiring %" dimension="Measures" valueExpression="IIF([Measures].[StockQty]=0,&quot;&quot;,ROUND(100*[Measures].[ExpiringQty]/[Measures].[StockQty],1))" formatString="#.#" />
</cube>
}

}
