/// Keeps the warehouse dashboard's queries computed in the BI result cache.
/// The dashboard viewer runs a query it does not find complete in the cache in the background
/// (%DeepSee.ResultSet:%ExecuteAsynch through the BI work queue). In this container those background queries
/// are cancelled ("Query cancelled") and the cancelled result stays cached, so every widget stays empty.
/// Run in-process here, the same queries complete, and the viewer then shows the cached results.
/// Each cube build makes the cached results stale, so every place that builds one of the dashboard's cubes
/// calls Warm for that cube: Setup.SetupBI, Setup.SetupDashboard (from SetupWarehouse) and HumidityKPI.Refresh.
Class HolidayRush.BI.Dashboard
{

Parameter DASHBOARD = "HolidayRush/Warehouse.dashboard";

/// Computes, in this process, the query of every pivot the dashboard uses (only those on cube pCube if given),
/// after dropping the cube's cached results (a cancelled result would otherwise be kept). A dashboard that is not
/// imported yet, or a cube with no facts yet, is not an error: there is nothing to warm.
ClassMethod Warm(pCube As %String = "") As %Status
{
    set sc = $$$OK
    try {
        if '##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(..#DASHBOARD) quit
        set dash = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(..#DASHBOARD, .sc)
        if $$$ISERR(sc) || '$isobject(dash) quit
        for i = 1:1:dash.widgets.Count() {
            set ds = dash.widgets.GetAt(i).dataSource
            if $piece(ds, ".", $length(ds, ".")) '= "pivot" continue
            set pivot = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(ds, .sc)
            if $$$ISERR(sc) quit
            if (pCube '= "") && ($zconvert(pivot.cubeName, "U") '= $zconvert(pCube, "U")) continue
            set mdx = $select(+pivot.manualMode: pivot.userMDX, 1: pivot.mdx)
            if mdx = "" continue
            // A cube with no facts yet (at image build the humidity cube is built after the dashboard is imported)
            // has nothing to show; HumidityKPI.Refresh warms it once it is built.
            if +##class(%DeepSee.Utils).%GetCubeFactCount(pivot.cubeName) = 0 continue
            set cube = $zconvert(pivot.cubeName, "U")
            if '$data(cleared(cube)) {
                set cleared(cube) = ""
                set sc = ##class(%DeepSee.Query.Engine).%ClearCache(pivot.cubeName, 1)
                if $$$ISERR(sc) quit
            }
            set rs = ##class(%DeepSee.ResultSet).%New()
            set sc = rs.%PrepareMDX(mdx)
            if $$$ISOK(sc) set sc = rs.%Execute()
            if $$$ISERR(sc) set sc = $$$ERROR($$$GeneralError, ds _ ": " _ $system.Status.GetErrorText(sc)) quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

}
