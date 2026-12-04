/// Registers the warehouse Business KPIs with SCO (SC.Core.Analytics.KPI.KpiDefinition), in the pattern of
/// HolidayRush.BI.SupplierOnTimeKPI: in-process through SCO's own KpiApiImpl, create or update by name, read back.
/// Thresholds are the author's call (SCO has one watching and one warning threshold, higher is worse); see docs/data-model.md.
Class HolidayRush.BI.WarehouseKPIs
{

Parameter EXPIRING = "HolidayRushExpiringPct";

Parameter LATESO = "HolidayRushLateSalesOrders";

Parameter REVENUE = "HolidayRushRevenueByProduct";

/// Expiring % thresholds (watching / warning). The dashboard's "expiring" meter repeats them (Tests.Warehouse checks).
Parameter EXPIRINGWATCH = 10;

Parameter EXPIRINGWARN = 20;

/// Late sales order % thresholds (watching / warning). The dashboard's "lateSO" meter repeats them.
Parameter LATESOWATCH = 5;

Parameter LATESOWARN = 15;

/// The three KPI bodies as registered.
ClassMethod Definitions() As %DynamicArray
{
    quit [
        {
            "name": (..#EXPIRING),
            "label": "Stock expiring within 3 weeks (% of quantity)",
            "description": ("Quantity in lots that expire within 21 days (not yet expired) as a percent of quantity on hand, by quantity (the dataset has no inventory value). Yellow from " _ ..#EXPIRINGWATCH _ ", red from " _ ..#EXPIRINGWARN _ "."),
            "type": "DeepSee", "baseObject": "ProductInventory", "status": "Active",
            "watchingThreshold": (..#EXPIRINGWATCH), "warningThreshold": (..#EXPIRINGWARN), "issueKpi": false, "defaultIssueSeverity": 2,
            "deepseeKpiSpec": {
                "namespace": ($namespace), "cube": "HolidayRushInventory", "kpiMeasure": "ExpiringPct", "valueType": "raw",
                "kpiDimensions": [
                    {"name": "item", "label": "Item", "cubeDimension": "[Item].[H1].[Item]"},
                    {"name": "location", "label": "Location", "cubeDimension": "[Location].[H1].[Location]"}
                ]
            }
        },
        {
            "name": (..#LATESO),
            "label": "Late sales order lines (%)",
            "description": ("Share of decided sales order lines (shipped, or open and past their promised date) that were late. The count is the cube measure LateLines of HolidayRushSales. Yellow from " _ ..#LATESOWATCH _ ", red from " _ ..#LATESOWARN _ "."),
            "type": "DeepSee", "baseObject": "SalesOrderLine", "status": "Active",
            "watchingThreshold": (..#LATESOWATCH), "warningThreshold": (..#LATESOWARN), "issueKpi": false, "defaultIssueSeverity": 2,
            "deepseeKpiSpec": {
                "namespace": ($namespace), "cube": "HolidayRushSales", "kpiMeasure": "LatePct", "valueType": "raw",
                "kpiDimensions": [
                    {"name": "product", "label": "Product", "cubeDimension": "[Product].[H1].[Product]"}
                ]
            }
        },
        {
            "name": (..#REVENUE),
            "label": "Revenue by product",
            "description": "Sum of sales order line amounts per product, cancelled lines excluded. No thresholds.",
            "type": "DeepSee", "baseObject": "SalesOrderLine", "status": "Active",
            "issueKpi": false, "defaultIssueSeverity": 2,
            "deepseeKpiSpec": {
                "namespace": ($namespace), "cube": "HolidayRushSales", "kpiMeasure": "Revenue", "valueType": "raw",
                "kpiDimensions": [
                    {"name": "product", "label": "Product", "cubeDimension": "[Product].[H1].[Product]"}
                ]
            }
        }
    ]
}

/// Creates each KPI, or updates it if it exists. Never duplicates. Verifies by reading each back.
ClassMethod Register() As %Status
{
    set sc = $$$OK
    try {
        if '$isobject($get(%response)) set %response = ##class(%CSP.Response).%New()
        if '$isobject($get(%request)) set %request = ##class(%CSP.Request).%New()
        set api = "SC.Core.API.KPI.KpiApiImpl", defs = ..Definitions(), it = defs.%GetIterator()
        while it.%GetNext(.k, .def) {
            set name = def.name
            if ..Exists(name) {
                do $classmethod(api, "UpdateKpiDefinition", name, def)
            } else {
                do $classmethod(api, "CreateKpiDefinition", def)
            }
            set kpi = $classmethod(api, "GetKpiDefinitionByName", name)
            if '$isobject(kpi) || (kpi.deepseeKpiSpec.kpiMeasure '= def.deepseeKpiSpec.kpiMeasure) {
                set sc = $$$ERROR($$$GeneralError, "KPI " _ name _ " was not registered as defined")
                quit
            }
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

ClassMethod Exists(pName As %String) As %Boolean
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name = ?", pName)
    do rs.%Next()
    quit rs.%GetData(1) > 0
}

}
