/// Registers the humidity Business KPI with SCO, as HolidayRush.BI.SupplierOnTimeKPI does. Value: the current
/// relative humidity (the newest reading), per warehouse with expandDimension=warehouse. Higher is worse:
/// watching from 70 (the alert level), warning from 80. "Hours above 70 % in the last 24 h" is the cube
/// measure HoursAbove70 (SCO's KPI framework has one measure per KPI and no relative time conditions, so the
/// 24 h window is computed into the readings by Reading.Refresh).
Class HolidayRush.BI.HumidityKPI
{

Parameter KPINAME = "HolidayRushHumidity";

/// Watching from the humidity alert level (Humidity.Rule.OPENABOVE); the dashboard's "humidity" meter repeats both.
Parameter WATCHING = 70;

Parameter WARNING = 80;

ClassMethod Definition() As %DynamicObject
{
    quit {
        "name": (..#KPINAME),
        "label": "Warehouse humidity (current RH %)",
        "description": ("Newest relative humidity reading per warehouse, in %. Yellow from " _ ..#WATCHING _ " (humidity alert level), red from " _ ..#WARNING _ ". Hours above 70 % in the last 24 h is the measure HoursAbove70 of cube HolidayRushHumidity."),
        "type": "DeepSee",
        "baseObject": "Location",
        "status": "Active",
        "watchingThreshold": (..#WATCHING),
        "warningThreshold": (..#WARNING),
        "issueKpi": false,
        "defaultIssueSeverity": 2,
        "deepseeKpiSpec": {
            "namespace": ($namespace),
            "cube": "HolidayRushHumidity",
            "kpiMeasure": "RH",
            "valueType": "raw",
            "kpiConditions": ["[Latest].[H1].[Latest].&[1]"],
            "kpiDimensions": [
                {"name": "warehouse", "label": "Warehouse", "cubeDimension": "[Warehouse].[H1].[Warehouse]"}
            ]
        }
    }
}

/// Creates the KPI, or updates it if it exists. Never duplicates. Verifies by reading it back.
ClassMethod Register() As %Status
{
    set sc = $$$OK
    try {
        if '$isobject($get(%response)) set %response = ##class(%CSP.Response).%New()
        if '$isobject($get(%request)) set %request = ##class(%CSP.Request).%New()
        set api = "SC.Core.API.KPI.KpiApiImpl", name = ..#KPINAME
        if ..Exists() {
            do $classmethod(api, "UpdateKpiDefinition", name, ..Definition())
        } else {
            do $classmethod(api, "CreateKpiDefinition", ..Definition())
        }
        set kpi = $classmethod(api, "GetKpiDefinitionByName", name)
        if '$isobject(kpi) || (kpi.deepseeKpiSpec.kpiMeasure '= "RH") || (kpi.warningThreshold '= ..#WARNING) {
            set sc = $$$ERROR($$$GeneralError, "KPI " _ name _ " was not registered as defined")
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

ClassMethod Exists() As %Boolean
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = ?", ..#KPINAME)
    do rs.%Next()
    quit rs.%GetData(1) > 0
}

/// Recomputes the reading flags, rebuilds the (small) cube and recomputes the dashboard query on it.
/// Called after every poll and after seeding.
ClassMethod Refresh() As %Status
{
    set sc = ##class(HolidayRush.Humidity.Reading).Refresh()
    if $$$ISOK(sc) set sc = ##class(%DeepSee.Utils).%BuildCube(##class(HolidayRush.BI.HumidityCube).#CUBENAME, 0, 0)
    // The dashboard's humidity meter reads this cube; recompute its query into the cache (see BI.Dashboard).
    if $$$ISOK(sc) set sc = ##class(HolidayRush.BI.Dashboard).Warm(##class(HolidayRush.BI.HumidityCube).#CUBENAME)
    quit sc
}

}
