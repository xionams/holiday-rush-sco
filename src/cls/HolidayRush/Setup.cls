/// One-command install entry point. Run() is idempotent: it is called at the end of the image
/// build (iris.script) and again by the tests, and a second call changes nothing.
/// Later tasks add one call each to Run().
Class HolidayRush.Setup
{

/// Where the Dockerfile puts the CrunchCo CSVs.
Parameter DATASETDIR = "/opt/holidayrush/dataset";

/// verbose=1 prints what the dataset load did (the image build uses it; tests stay quiet).
ClassMethod Run(verbose As %Boolean = 0) As %Status
{
    set sc = ##class(HolidayRush.Dataset).Load(..#DATASETDIR, verbose)
    if $$$ISOK(sc) set sc = ..SetupApi(verbose)
    if $$$ISOK(sc) set sc = ..SetupBI(verbose)
    quit sc
}

/// The REST API's web application and its read-only role. Idempotent: existing objects are updated, not duplicated.
/// The app allows unauthenticated access only (no password login), so its requests run as UnknownUser.
/// UnknownUser gets nothing by itself: the app's MatchRoles gives just HolidayRushReader for this app's requests.
/// HolidayRushReader holds the database resource of the SC code/data database and SELECT on the SC_Data tables
/// that HolidayRush.Data.Access reads. No %All, no %Developer, no write access to any SC_Data table.
ClassMethod SetupApi(verbose As %Boolean = 0) As %Status
{
    set ns = $namespace, sc = $$$OK
    try {
        // SQL privileges are granted in the data namespace, before switching to %SYS for the security objects.
        for t = "Product", "ProductInventory", "PurchaseOrderLine", "PurchaseOrder", "Supplier", "SupplyShipmentLine", "SupplyShipment", "SalesOrderLine", "SalesOrder", "SalesShipmentLine", "SalesShipment", "Location" {
            set tables($increment(tables)) = "SC_Data." _ t
        }
        set role = ..#ROLE
        new $namespace
        set $namespace = "%SYS"
        // The role is created once; its resources and privileges are (re)stated on every run.
        set props("Description") = "Read-only access for the Holiday Rush REST API (unauthenticated web application)"
        set props("Resources") = ..#DBRESOURCE
        if ##class(Security.Roles).Exists(role) {
            set sc = ##class(Security.Roles).Modify(role, .props)
        } else {
            set sc = ##class(Security.Roles).Create(role, props("Description"), props("Resources"))
        }
        if $$$ISERR(sc) quit
        set $namespace = ns
        for i = 1:1:tables {
            set rs = ##class(%SQL.Statement).%ExecDirect(, "GRANT SELECT ON " _ tables(i) _ " TO " _ role)
            if rs.%SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "GRANT on " _ tables(i) _ ": " _ rs.%Message) quit
        }
        if $$$ISERR(sc) quit
        set $namespace = "%SYS"
        kill props
        set props("NameSpace") = ns
        set props("DispatchClass") = "HolidayRush.API.v1"
        set props("Description") = "Holiday Rush: Next-Expiring Lot API"
        set props("Enabled") = 1
        set props("AutheEnabled") = 64
        set props("MatchRoles") = ":" _ role
        set props("UseCookies") = 0
        // Without this the REST service is "not enabled for application" and every request is a 404.
        // It is a service switch, not a privilege.
        set props("CSPZENEnabled") = 1
        set props("InbndWebServicesEnabled") = 0
        set props("IsNameSpaceDefault") = 0
        set props("DeepSeeEnabled") = 0
        set props("iKnowEnabled") = 0
        set props("Recurse") = 1
        if ##class(Security.Applications).Exists(..#APPNAME) {
            set sc = ##class(Security.Applications).Modify(..#APPNAME, .props)
        } else {
            set sc = ##class(Security.Applications).Create(..#APPNAME, .props)
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    if verbose, $$$ISOK(sc) write "REST API web application ", ..#APPNAME, " and role ", ..#ROLE, " ready", !
    quit sc
}

/// Supplier on-time facts as of the business date, the cube built over them, and the Business KPI. Idempotent:
/// facts and cube are rebuilt, the KPI is updated in place.
ClassMethod SetupBI(verbose As %Boolean = 0) As %Status
{
    set sc = ##class(HolidayRush.Facts.Builder).BuildPOLines(##class(HolidayRush.Config).BusinessDate())
    if $$$ISOK(sc) set sc = ##class(%DeepSee.Utils).%BuildCube(##class(HolidayRush.BI.SupplierCube).#CUBENAME, 0, 0)
    if $$$ISOK(sc) set sc = ##class(HolidayRush.BI.SupplierOnTimeKPI).Register()
    if verbose, $$$ISOK(sc) write "Supplier on-time facts, cube and KPI ready", !
    quit sc
}

Parameter APPNAME = "/api/holidayrush/v1";

Parameter ROLE = "HolidayRushReader";

/// Database resource of the SC namespace's database (code and data live there); read-only is tried first, see data-model.md.
Parameter DBRESOURCE = "%DB_SC:R";

}
