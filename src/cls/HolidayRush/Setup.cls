/// One-command install entry point. Run() is idempotent: it is called at the end of the image
/// build (iris.script) and again by the tests, and a second call changes nothing.
/// Later tasks add one call each to Run().
Class HolidayRush.Setup
{

/// Where the image keeps our files (Dockerfile): dataset/ (CrunchCo CSVs), data/ (our own dataset), src/, web/ (built).
Parameter ROOT = "/opt/holidayrush/";

/// A directory of the install, with a trailing slash: "dataset" (CrunchCo CSVs), "data" (our own dataset), "src"
/// (sources, src/dfi holds the dashboard) or "web" (the built screen). In the Docker image they are under ROOT.
/// After an IPM install (InstallModule) they are in the module's directory, the repository layout, where the built
/// screen is web/dist/.
ClassMethod Path(pName As %String) As %String
{
    set root = ##class(HolidayRush.Config).Get("install.root")
    if root = "" quit ..#ROOT _ pName _ "/"
    // data/ and src/dfi/ are copied by module.xml's FileCopy to install.files, which outlives the module folder.
    set files = ##class(HolidayRush.Config).Get("install.files")
    if (files '= "") && $lf($lb("data", "src"), pName) quit files _ pName _ "/"
    // -DDataset=/path on zpm load/install (module.xml Default) points at the CrunchCo CSVs outside the module folder.
    if pName = "dataset", ##class(HolidayRush.Config).Get("install.dataset") '= "" quit ##class(HolidayRush.Config).Get("install.dataset")
    quit root _ $case(pName, "web": "web/dist", : pName) _ "/"
}

/// IPM entry point (module.xml, Activate phase): the same install as the image build, from the module's directory.
/// pRoot is IPM's ${root}; pFiles is where module.xml's FileCopy put data/ and src/dfi/; pDataset (zpm -DDataset=...)
/// is a folder of CrunchCo CSVs. Without pDataset the CSVs are read from pRoot/dataset/ (copy the contest template's dataset/
/// folder there); if it has none and SC_Data already holds the CrunchCo data (loaded earlier, for example with
/// SCO Workbench), the load is skipped; with neither it is an error. Sam's screen (/sam) needs web/dist/, built with
/// `npm ci && npm run build` in web/; without it /sam is skipped with a message and everything else is installed.
/// Unlike the image build, the humidity poll starts at once (the production is updated) and live data is kept.
ClassMethod InstallModule(pRoot As %String, pFiles As %String = "", pDataset As %String = "") As %Status
{
    set sc = $$$OK
    try {
        set root = ##class(%File).NormalizeDirectory(pRoot)
        if '##class(%File).DirectoryExists(root) set sc = $$$ERROR($$$GeneralError, "HolidayRush: module root " _ pRoot _ " not found") quit
        set files = $select(pFiles = "": "", 1: ##class(%File).NormalizeDirectory(pFiles))
        if (files '= "") && '##class(%File).Exists(files _ "data/humid-week.csv") set sc = $$$ERROR($$$GeneralError, "HolidayRush: " _ files _ "data/humid-week.csv not found (module.xml FileCopy)") quit
        set dataset = $select(pDataset = "": "", 1: ##class(%File).NormalizeDirectory(pDataset))
        if (dataset '= "") && '##class(%File).DirectoryExists(dataset) set sc = $$$ERROR($$$GeneralError, "HolidayRush: dataset folder " _ pDataset _ " not found") quit
        do ##class(HolidayRush.Config).Set("install.root", root), ##class(HolidayRush.Config).Set("install.files", files)
        do ##class(HolidayRush.Config).Set("install.dataset", dataset)
        write "HolidayRush: installing from ", root, $select(files = "": "", 1: " (data and dashboard from " _ files _ ")"), !
        set tl = $tlevel
        set sc = ..Run(1, 0)
    } catch ex {
        set sc = ex.AsStatus()
    }
    // IPM runs this inside a transaction that it commits afterwards. Adding the poll host to the running production
    // (Ens.Director:UpdateProduction, in SetupHumidity) commits that transaction early; without reopening it, IPM's own
    // TCOMMIT fails with <COMMAND> (seen on the first real zpm "load").
    // Partial commit: everything written before that point (IPM's own records for this module, the dataset, the API,
    // cubes, KPIs, dashboard, SSL config, the demo week) is committed then and is NOT rolled back if a later step or
    // IPM itself fails; the transaction reopened here holds only what comes after (the /sam application and IPM's
    // final records). Every Setup step is idempotent, so a failed install is repaired by running zpm "load" again.
    while $tlevel < $get(tl) { tstart }
    quit sc
}

/// The CrunchCo load. In the image the CSVs must be there. After an IPM install a dataset/ folder without CSVs is
/// accepted only if SC_Data already holds the CrunchCo suppliers.
ClassMethod LoadDataset(verbose As %Boolean = 0) As %Status
{
    set dir = ..Path("dataset")
    if ##class(HolidayRush.Config).Get("install.root") '= "" {
        set rs = ##class(%ResultSet).%New("%File:FileSet")
        do rs.Execute(dir, "*.csv", "Name")
        if 'rs.%Next() {
            set n = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data.Supplier")
            do n.%Next()
            if n.%GetData(1) = 0 quit $$$ERROR($$$GeneralError, "HolidayRush: no CrunchCo CSVs in " _ dir _ " and SC_Data is empty; copy the contest template's dataset/ folder there")
            if verbose write "Dataset: no CSVs in ", dir, "; SC_Data already holds ", n.%GetData(1), " suppliers, load skipped", !
            quit $$$OK
        }
    }
    quit ##class(HolidayRush.Dataset).Load(dir, verbose)
}

/// verbose=1 prints what the dataset load did (the image build uses it; tests stay quiet).
/// build=1 (only iris.script, at image build): the poll host is added to the production without starting it, and
/// the end of the run removes any live humidity data, so the image ships the demo stream only.
ClassMethod Run(verbose As %Boolean = 0, build As %Boolean = 0) As %Status
{
    set sc = ..LoadDataset(verbose)
    if $$$ISOK(sc) set sc = ..SetupApi(verbose)
    if $$$ISOK(sc) set sc = ..SetupBI(verbose)
    if $$$ISOK(sc) set sc = ..SetupWarehouse(verbose)
    if $$$ISOK(sc) set sc = ..SetupDeepSee(verbose)
    if $$$ISOK(sc) set sc = ..SetupHumidity(verbose, build)
    if $$$ISOK(sc) {
        // An IPM install without the built screen skips /sam; the image always has it.
        if (##class(HolidayRush.Config).Get("install.root") '= "") && '##class(%File).Exists(..Path("web") _ "index.html") {
            write "Sam's Morning: ", ..Path("web"), "index.html not found, /sam skipped (build it with npm ci && npm run build in web/, then load again)", !
        } else {
            set sc = ..SetupWeb(verbose)
        }
    }
    if $$$ISOK(sc), build set sc = ..ClearLive(verbose)
    quit sc
}

/// Removes every live humidity reading, live episode and live (Open-Meteo) SCO issue, and the source status and
/// last-poll time, then refreshes the humidity cube. The demo stream is kept. Used at the end of the image build.
/// pWarehouse limits it to one warehouse id (readings, episodes and issues of that warehouse only); the source status
/// and last-poll time, which are not per warehouse, are then left alone. The tests use it with their own warehouse.
ClassMethod ClearLive(verbose As %Boolean = 0, pWarehouse As %String = "") As %Status
{
    set sc = $$$OK
    try {
        set del(1) = "DELETE FROM SC_Data.Issue WHERE source = 'open-meteo'" _ $select(pWarehouse = "": "", 1: " AND impactedObjectId = ?")
        set del(2) = "DELETE FROM HolidayRush_Humidity.Episode WHERE IsDemo = 0" _ $select(pWarehouse = "": "", 1: " AND WarehouseId = ?")
        set del(3) = "DELETE FROM HolidayRush_Humidity.Reading WHERE Source = 'live'" _ $select(pWarehouse = "": "", 1: " AND WarehouseId = ?")
        for i = 1:1:3 {
            set sql = del(i)
            if pWarehouse = "" {
                set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
            } else {
                set rs = ##class(%SQL.Statement).%ExecDirect(, sql, pWarehouse)
            }
            if rs.%SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, sql _ ": " _ rs.%Message) quit
        }
        if $$$ISERR(sc) quit
        if pWarehouse = "" kill ^HolidayRush.Config("humidity.sourceStatus"), ^HolidayRush.Config("humidity.lastPoll")
        set sc = ##class(HolidayRush.BI.HumidityKPI).Refresh()
    } catch ex {
        set sc = ex.AsStatus()
    }
    if verbose, $$$ISOK(sc) write "Humidity: no live readings, episodes or issues left in the image", !
    quit sc
}

/// Sam's Morning: the static web application /sam over the files the Dockerfile's node stage built (Path("web")).
/// Idempotent. Unauthenticated, files only: no dispatch class and no MatchRoles, so a request runs as UnknownUser,
/// which holds no roles; the page calls the REST API on the same origin. IRIS has no default document for a static
/// app, so the web gateway (webgateway/CSP.conf) redirects /sam/ to /sam/index.html.
ClassMethod SetupWeb(verbose As %Boolean = 0) As %Status
{
    set sc = $$$OK
    try {
        set props("NameSpace") = $namespace, props("Path") = ..Path("web")   // Path reads our config: before the switch to %SYS
        new $namespace
        set $namespace = "%SYS"
        set props("Description") = "Holiday Rush: Sam's Morning screen (static files)"
        set props("Enabled") = 1
        set props("AutheEnabled") = 64
        set props("MatchRoles") = ""
        set props("DispatchClass") = ""
        set props("ServeFiles") = 1
        set props("ServeFilesTimeout") = 3600
        set props("Recurse") = 1
        set props("UseCookies") = 0
        set props("RedirectEmptyPath") = 1
        set props("CSPZENEnabled") = 0
        set props("HyperEvent") = 0
        set props("InbndWebServicesEnabled") = 0
        set props("IsNameSpaceDefault") = 0
        set props("DeepSeeEnabled") = 0
        set props("iKnowEnabled") = 0
        if ##class(Security.Applications).Exists(..#WEBAPP) {
            set sc = ##class(Security.Applications).Modify(..#WEBAPP, .props)
        } else {
            set sc = ##class(Security.Applications).Create(..#WEBAPP, .props)
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    if verbose, $$$ISOK(sc) write "Web application ", ..#WEBAPP, " (Sam's Morning) ready", !
    quit sc
}

/// Humidity alerts: the SSL client configuration for Open-Meteo, the humidity cube and KPI, the demo episode, and
/// the poll host in SCO's production. Idempotent. Does not poll the network (the production does that at runtime).
/// build=1: the host is added but the running production is not updated, so nothing polls during the image build.
ClassMethod SetupHumidity(verbose As %Boolean = 0, build As %Boolean = 0) As %Status
{
    set sc = ..SetupSSL()
    if $$$ISOK(sc) set sc = ##class(HolidayRush.BI.HumidityKPI).Refresh()
    if $$$ISOK(sc) set sc = ##class(HolidayRush.BI.HumidityKPI).Register()
    if $$$ISOK(sc) set sc = ##class(HolidayRush.Humidity.Demo).SeedEpisode()
    if $$$ISOK(sc) set sc = ##class(HolidayRush.Humidity.ProductionItem).Add('build)
    if verbose, $$$ISOK(sc) write "Humidity: SSL config, cube, KPI, demo episode and production item ready", !
    quit sc
}

/// The system CA bundle without expired certificates: IRIS logs a severity-3 line to messages.log for each expired
/// certificate it loads (an Entrust root expired 2026-11-27), which would fail the tests and alarm the operator.
/// Returns the pruned file's path, or the whole bundle if pruning fails.
ClassMethod CABundle() As %String [ Private ]
{
    set out = $system.Util.ManagerDirectory() _ "holidayrush-ca.pem", all = "/etc/ssl/certs/ca-certificates.crt"
    set cmd = "set -e; d=$(mktemp -d); csplit -s -z -f $d/c- " _ all _ " '/-----BEGIN CERTIFICATE-----/' '{*}'; " _
        "for f in $d/c-*; do openssl x509 -in $f -checkend 0 -noout >/dev/null 2>&1 && cat $f; done > " _ out _ "; rm -rf $d; test -s " _ out
    set rc = $zf(-100, "", "sh", "-c", cmd)
    quit $select(rc = 0: out, 1: all)
}

/// SSL client configuration HolidayRushSSL (system CA bundle, server certificate verified) for https calls.
ClassMethod SetupSSL() As %Status
{
    set ns = $namespace, sc = $$$OK
    set name = ##class(HolidayRush.Humidity.OpenMeteo).#SSLCONFIG, caFile = ..CABundle()
    try {
        new $namespace
        set $namespace = "%SYS"
        set props("Type") = 0, props("VerifyPeer") = 1, props("VerifyHostname") = 1
        set props("CAFile") = caFile
        set props("Protocols") = 24
        if ##class(Security.SSLConfigs).Exists(name) {
            set sc = ##class(Security.SSLConfigs).Modify(name, .props)
        } else {
            set sc = ##class(Security.SSLConfigs).Create(name, .props)
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// The REST API's web application and its read-only role. Idempotent: existing objects are updated, not duplicated.
/// The app allows unauthenticated access only (no password login), so its requests run as UnknownUser.
/// UnknownUser gets nothing by itself: the app's MatchRoles gives just HolidayRushReader for this app's requests.
/// HolidayRushReader holds the database resource of the SC code/data database and SELECT on the SC_Data tables
/// that HolidayRush.Data.Access reads (Issue included), plus SELECT on the two humidity tables the morning summary
/// reads. No %All, no %Developer, no write access to any SC_Data table.
ClassMethod SetupApi(verbose As %Boolean = 0) As %Status
{
    set ns = $namespace, sc = $$$OK
    try {
        // SQL privileges are granted in the data namespace, before switching to %SYS for the security objects.
        for t = "Product", "ProductInventory", "PurchaseOrderLine", "PurchaseOrder", "Supplier", "SupplyShipmentLine", "SupplyShipment", "SalesOrderLine", "SalesOrder", "SalesShipmentLine", "SalesShipment", "Location", "Issue" {
            set tables($increment(tables)) = "SC_Data." _ t
        }
        for t = "Reading", "Episode" {
            set tables($increment(tables)) = "HolidayRush_Humidity." _ t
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

/// Warehouse facts as of the business date, the inventory and sales cubes built over them, and the warehouse KPIs.
/// Idempotent: facts and cubes are rebuilt, the KPIs are updated in place.
ClassMethod SetupWarehouse(verbose As %Boolean = 0) As %Status
{
    set asOf = ##class(HolidayRush.Config).BusinessDate()
    set sc = ##class(HolidayRush.Facts.Builder).BuildLots(asOf)
    if $$$ISOK(sc) set sc = ##class(HolidayRush.Facts.Builder).BuildSOLines(asOf)
    if $$$ISOK(sc) set sc = ##class(%DeepSee.Utils).%BuildCube(##class(HolidayRush.BI.InventoryCube).#CUBENAME, 0, 0)
    if $$$ISOK(sc) set sc = ##class(%DeepSee.Utils).%BuildCube(##class(HolidayRush.BI.SalesCube).#CUBENAME, 0, 0)
    if $$$ISOK(sc) set sc = ##class(HolidayRush.BI.WarehouseKPIs).Register()
    if $$$ISOK(sc) set sc = ..SetupDashboard()
    if verbose, $$$ISOK(sc) write "Warehouse facts, cubes, KPIs and dashboard ready", !
    quit sc
}

/// Turns on DeepSee (BI) for SCO's own CSP application of the namespace (CSPAPP), so the dashboard viewer URL
/// opens instead of answering Forbidden. Only DeepSeeEnabled is set; every other setting of the application
/// (authentication, roles, paths) stays as SCO installed it. Idempotent.
ClassMethod SetupDeepSee(verbose As %Boolean = 0) As %Status
{
    set sc = $$$OK
    try {
        new $namespace
        set $namespace = "%SYS"
        if '##class(Security.Applications).Exists(..#CSPAPP) {
            set sc = $$$ERROR($$$GeneralError, "CSP application " _ ..#CSPAPP _ " not found")
            quit
        }
        set props("DeepSeeEnabled") = 1
        set sc = ##class(Security.Applications).Modify(..#CSPAPP, .props)
    } catch ex {
        set sc = ex.AsStatus()
    }
    if verbose, $$$ISOK(sc) write "DeepSee enabled on ", ..#CSPAPP, " (dashboard viewer)", !
    quit sc
}

/// Imports the dashboard and the pivots behind it (src/dfi/*.DFI) into the SC namespace's BI user library.
/// Importing replaces an item of the same name, so running it again leaves one dashboard.
ClassMethod SetupDashboard() As %Status
{
    set sc = $$$OK
    try {
        set sc = ##class(%DeepSee.UserLibrary.Utils).%ImportContainer(..DFIFile(), 1, 0)
        if $$$ISERR(sc) quit
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM %DeepSee_UserLibrary.FolderItem WHERE fullName = ?", ..#DASHBOARD)
        do rs.%Next()
        if rs.%GetData(1) '= 1 {
            set sc = $$$ERROR($$$GeneralError, "dashboard " _ ..#DASHBOARD _ " was not imported from " _ ..DFIFile())
            quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

Parameter APPNAME = "/api/holidayrush/v1";

/// Sam's Morning: the web application (its files are in Path("web")).
Parameter WEBAPP = "/sam";

/// The dashboard and the pivots behind it, exported with %DeepSee.UserLibrary.Utils:%ExportContainer.
ClassMethod DFIFile() As %String
{
    quit ..Path("src") _ "dfi/HolidayRush-Warehouse.dashboard.DFI"
}

Parameter DASHBOARD = "HolidayRush/Warehouse.dashboard";

/// SCO's CSP application for the SC namespace, which serves the dashboard viewer (_DeepSee.UserPortal.*.zen).
Parameter CSPAPP = "/csp/sc";

Parameter ROLE = "HolidayRushReader";

/// Database resource of the SC namespace's database (code and data live there); read-only is tried first, see data-model.md.
Parameter DBRESOURCE = "%DB_SC:R";

}
