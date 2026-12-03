/// Registers the supplier on-time Business KPI with SCO (SC.Core.Analytics.KPI.KpiDefinition) so it shows in
/// SCO and SCO Workbench. In-process through SCO's own KpiApiImpl (HTTP as superuser answers 401), as in
/// docs/data-model.md. The registered measure is the LATE % of the cube (100 - OnTimePct): SCO has one
/// watching (yellow) and one warning (red) threshold, which read as "higher is worse".
Class HolidayRush.BI.SupplierOnTimeKPI
{

Parameter KPINAME = "HolidayRushSupplierOnTime";

/// Late % at or above this is watching (amber); on-time 90 %.
Parameter WATCHING = 10;

/// Late % at or above this is warning (red); on-time 75 %.
Parameter WARNING = 25;

/// The KPI body as registered.
ClassMethod Definition() As %DynamicObject
{
    quit {
        "name": (..#KPINAME),
        "label": "Supplier on-time delivery (late %)",
        "description": "Share of decided purchase order lines (delivered, or open and past due) that were late, per supplier. On-time % = 100 - this value. Yellow from 10 (on-time below 90), red from 25 (on-time below 75).",
        "type": "DeepSee",
        "baseObject": "PurchaseOrderLine",
        "status": "Active",
        "watchingThreshold": (..#WATCHING),
        "warningThreshold": (..#WARNING),
        "issueKpi": false,
        "defaultIssueSeverity": 2,
        "deepseeKpiSpec": {
            "namespace": ($namespace),
            "cube": "HolidayRushSupplierDelivery",
            "kpiMeasure": "LatePct",
            "valueType": "raw",
            "kpiDimensions": [
                {"name": "supplier", "label": "Supplier", "cubeDimension": "[Supplier].[H1].[Supplier]"},
                {"name": "item", "label": "Item", "cubeDimension": "[Item].[H1].[Item]"}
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
        if '$isobject(kpi) || (kpi.deepseeKpiSpec.kpiMeasure '= "LatePct") || (kpi.warningThreshold '= ..#WARNING) {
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

}
