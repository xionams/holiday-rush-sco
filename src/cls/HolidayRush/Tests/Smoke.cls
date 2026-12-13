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

/// A CSV that matches no SC_Data table is an error, not a silent skip, and nothing is loaded.
Method TestUnmatchedCsvIsAnError()
{
    set dir = ##class(%File).NormalizeDirectory(##class(%File).TempFilename("hrcsv"))
    do $$$AssertTrue(##class(%File).CreateDirectoryChain(dir), "temp dir " _ dir)
    do $$$AssertTrue(##class(%File).CopyFile(##class(HolidayRush.Setup).Path("dataset") _ "suppliers.csv", dir _ "suppliers.csv"), "copy suppliers.csv")
    set f = ##class(%Stream.FileCharacter).%New()
    do f.LinkToFile(dir _ "giftWrapOptions.csv")
    do f.WriteLine("ID,Name"), f.WriteLine("GW-1,Red ribbon")
    do $$$AssertStatusOK(f.%Save(), "write giftWrapOptions.csv")
    kill f
    set sc = ##class(HolidayRush.Dataset).Load(dir, 0)
    do $$$AssertStatusNotOK(sc, "Load fails on a CSV that matches no table")
    do $$$AssertTrue($system.Status.GetErrorText(sc) [ "giftWrapOptions.csv", "the error names the file: " _ $system.Status.GetErrorText(sc))
    do $$$AssertEquals(..Count("SC_Data.Supplier"), 6, "Supplier rows unchanged")
    do ##class(%File).RemoveDirectoryTree(dir)
}

/// Paths: the image layout by default; the repository layout under an IPM module root (web/dist for the screen).
Method TestPathsImageAndModule()
{
    set saved = ##class(HolidayRush.Config).Get("install.root"), savedFiles = ##class(HolidayRush.Config).Get("install.files")
    set savedDataset = ##class(HolidayRush.Config).Get("install.dataset")
    try {
        do ##class(HolidayRush.Config).Set("install.root", ""), ##class(HolidayRush.Config).Set("install.files", ""), ##class(HolidayRush.Config).Set("install.dataset", "")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("dataset"), "/opt/holidayrush/dataset/", "image: dataset")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("data"), "/opt/holidayrush/data/", "image: our dataset")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("web"), "/opt/holidayrush/web/", "image: built screen")
        do $$$AssertEquals(##class(HolidayRush.Setup).DFIFile(), "/opt/holidayrush/src/dfi/HolidayRush-Warehouse.dashboard.DFI", "image: dashboard")
        do $$$AssertEquals(##class(HolidayRush.Humidity.Demo).File(), "/opt/holidayrush/data/humid-week.csv", "image: humid week")
        do ##class(HolidayRush.Config).Set("install.root", "/home/irisowner/holiday-rush-sco/")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("dataset"), "/home/irisowner/holiday-rush-sco/dataset/", "module: dataset")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("web"), "/home/irisowner/holiday-rush-sco/web/dist/", "module: built screen")
        do $$$AssertEquals(##class(HolidayRush.Setup).DFIFile(), "/home/irisowner/holiday-rush-sco/src/dfi/HolidayRush-Warehouse.dashboard.DFI", "module: dashboard")
        // Installed from a package: data/ and src/dfi/ come from the FileCopy target, dataset/ and web/ from the module root.
        do ##class(HolidayRush.Config).Set("install.files", "/usr/irissys/mgr/holidayrush/")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("data"), "/usr/irissys/mgr/holidayrush/data/", "package: our dataset")
        do $$$AssertEquals(##class(HolidayRush.Setup).DFIFile(), "/usr/irissys/mgr/holidayrush/src/dfi/HolidayRush-Warehouse.dashboard.DFI", "package: dashboard")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("dataset"), "/home/irisowner/holiday-rush-sco/dataset/", "package: dataset from the root")
        do ##class(HolidayRush.Config).Set("install.dataset", "/home/irisowner/dataset/")
        do $$$AssertEquals(##class(HolidayRush.Setup).Path("dataset"), "/home/irisowner/dataset/", "package: -DDataset")
        do ##class(HolidayRush.Config).Set("install.dataset", "")
        do ##class(HolidayRush.Config).Set("install.files", "")
        // A module root whose dataset/ has no CSVs: the CrunchCo data is already in SC_Data, so the load is skipped.
        set dir = ##class(%File).NormalizeDirectory(##class(%File).TempFilename("hrmod"))
        do $$$AssertTrue(##class(%File).CreateDirectoryChain(dir _ "dataset"), "empty dataset dir")
        do ##class(HolidayRush.Config).Set("install.root", dir)
        do $$$AssertStatusOK(##class(HolidayRush.Setup).LoadDataset(0), "no CSVs, data present: skipped")
        do ##class(%File).RemoveDirectoryTree(dir)
    } catch ex {
        do $$$AssertStatusOK(ex.AsStatus(), "no exception")
    }
    do ##class(HolidayRush.Config).Set("install.root", saved), ##class(HolidayRush.Config).Set("install.files", savedFiles), ##class(HolidayRush.Config).Set("install.dataset", savedDataset)
}

ClassMethod Count(table As %String) As %Integer
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM " _ table)
    do rs.%Next()
    quit rs.%GetData(1)
}

}
