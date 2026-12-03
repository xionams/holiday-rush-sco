/// Smoke tests for the install: Setup.Run() is idempotent and the CrunchCo dataset is in SC_Data.
Class HolidayRush.Tests.Smoke Extends %UnitTest.TestCase
{

Method TestSetupRuns()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).Run(), "first Run()")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).Run(), "second Run()")
}

/// CSV line count minus header: suppliers.csv = 6, purchaseOrderLines.csv = 2974.
Method TestDatasetLoadedAndIdempotent()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).Run(), "Run()")
    do $$$AssertEquals(..Count("SC_Data.Supplier"), 6, "Supplier rows")
    do $$$AssertEquals(..Count("SC_Data.PurchaseOrderLine"), 2974, "PurchaseOrderLine rows")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).Run(), "Run() again")
    do $$$AssertEquals(..Count("SC_Data.Supplier"), 6, "Supplier rows after second Run()")
    do $$$AssertEquals(..Count("SC_Data.PurchaseOrderLine"), 2974, "PurchaseOrderLine rows after second Run()")
}

/// The columns later tasks depend on must really be filled, not just the uids.
Method TestKeyColumnsMapped()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).Run(), "Run()")
    do $$$AssertEquals(..Count("SC_Data.ProductInventory"), 120, "ProductInventory rows")
    do $$$AssertEquals(..Count("SC_Data.ProductInventory WHERE siteLocationId IS NULL OR siteLocationId = ''"), 0, "ProductInventory rows without siteLocationId")
    do $$$AssertEquals(..Count("SC_Data.SupplyShipmentLine"), 2786, "SupplyShipmentLine rows")
    do $$$AssertEquals(..Count("SC_Data.SupplyShipmentLine WHERE purchaseOrderLineId IS NULL OR purchaseOrderLineId = ''"), 0, "SupplyShipmentLine rows without purchaseOrderLineId")
    do $$$AssertEquals(..Count("SC_Data.PurchaseOrder WHERE requestedDeliveryDate IS NULL"), 0, "PurchaseOrder rows without requestedDeliveryDate")
}

ClassMethod Count(table As %String) As %Integer
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM " _ table)
    do rs.%Next()
    quit rs.%GetData(1)
}

}
