/// Humidity cube over HolidayRush.Humidity.Reading. Measures: RH (the reading), HoursAbove70 (hours over 70 %
/// within 24 h of the newest reading of the stream). Dimension Latest = 1 selects each warehouse's newest reading.
Class HolidayRush.BI.HumidityCube Extends %DeepSee.CubeDefinition [ DependsOn = HolidayRush.Humidity.Reading ]
{

Parameter CUBENAME = "HolidayRushHumidity";

XData Cube [ XMLNamespace = "http://www.intersystems.com/deepsee" ]
{
<cube name="HolidayRushHumidity" displayName="Humidity" sourceClass="HolidayRush.Humidity.Reading" countMeasureName="ReadingCount" bitmapChunkInMemory="false" precompute="0" defaultListing="">
<dimension name="Warehouse" displayName="Warehouse" hasAll="true" allCaption="All Warehouses">
<hierarchy name="H1">
<level name="Warehouse" displayName="Warehouse" sourceProperty="WarehouseName" />
</hierarchy>
</dimension>
<dimension name="Source" displayName="Source" hasAll="true" allCaption="All Sources">
<hierarchy name="H1">
<level name="Source" displayName="Source" sourceProperty="Source" />
</hierarchy>
</dimension>
<dimension name="Latest" displayName="Latest reading" sourceProperty="IsLatest" hasAll="true" allCaption="All Readings">
<hierarchy name="H1">
<level name="Latest" displayName="Latest" sourceProperty="IsLatest" />
</hierarchy>
</dimension>
<measure name="RH" displayName="Relative humidity %" sourceProperty="RH" aggregate="MAX" type="number" />
<measure name="HoursAbove70" displayName="Hours above 70% (24h)" sourceProperty="RecentHoursAbove70" aggregate="SUM" type="number" />
</cube>
}

}
