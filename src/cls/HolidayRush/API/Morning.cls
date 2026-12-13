/// The payload of GET /api/holidayrush/v1/morning: everything Sam's Morning screen shows, in one object.
/// Read-only: it runs as the HolidayRushReader role, so supplier and late-sales figures are computed in memory
/// for the requested date (HolidayRush.Timeliness over the Access lines), never read from or written to the fact tables.
/// SC tables are read through HolidayRush.Data.Access; only our own humidity tables are read here.
Class HolidayRush.API.Morning
{

Parameter LISTLIMIT = 10;

Parameter OLDESTLIMIT = 5;

/// At-risk lots expiring within this many days are "sell now" (the totals' within3Days).
Parameter SOONDAYS = 3;

Parameter DASHBOARD = "/csp/SC/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=HolidayRush/Warehouse.dashboard";

/// Base of the per-issue link (the API's own issue route; SCO ships no page that shows one issue).
Parameter ISSUEBASE = "/api/holidayrush/v1/issues/";

/// pAsOf is a $HOROLOG day number.
ClassMethod Build(pAsOf As %Date) As %DynamicObject
{
    set names = ##class(HolidayRush.Data.Access).ItemNames(), lots = ##class(HolidayRush.Data.Access).AllLots()
    set atRisk = ..AtRisk(lots, names, pAsOf, .atRiskTotal), useNext = ..UseNext(lots, names, pAsOf, .useNextTotal)
    quit {
        "businessDate": ($zdate(pAsOf, 3)),
        "actions": (..Actions()),
        "atRisk": (atRisk),
        "atRiskTotal": (atRiskTotal),
        "useNext": (useNext),
        "useNextTotal": (useNextTotal),
        "suppliers": (..Suppliers(pAsOf)),
        "lateSales": (..LateSales(pAsOf)),
        "humidity": (..Humidity()),
        "links": {"dashboard": (..#DASHBOARD), "issues": null}
    }
}

/// Open issues, most severe first, then newest first.
ClassMethod Actions() As %DynamicArray
{
    set it = ##class(HolidayRush.Data.Access).OpenIssues().%GetIterator()
    while it.%GetNext(, .i) { set sort(-i.severity, ..Iso(i.createdAt), i.issueId) = i }
    set out = [], sev = ""
    for {
        set sev = $order(sort(sev)) quit:sev=""
        set at = ""
        for {
            set at = $order(sort(sev, at), -1) quit:at=""
            set id = ""
            for {
                set id = $order(sort(sev, at, id)) quit:id=""
                set i = sort(sev, at, id)
                set row = {
                    "issueId": (id), "title": (i.title), "severity": ($select(i.severity >= 3: "high", i.severity = 2: "medium", 1: "low")),
                    "createdAt": (at), "link": (..#ISSUEBASE _ $zconvert(id, "O", "URL"))
                }
                do row.%Set("isDemo", i.isDemo, "boolean")
                do out.%Push(row)
            }
        }
    }
    quit out
}

/// The first LISTLIMIT at-risk lots. pTotal returns every lot in the window:
/// {"lots", "units", "within3Days": {"lots", "units", "lastExpiry" (YYYY-MM-DD, null if none)}}.
ClassMethod AtRisk(pLots As %DynamicArray, pNames As %DynamicObject, pAsOf As %Date, Output pTotal As %DynamicObject) As %DynamicArray
{
    set all = ##class(HolidayRush.Lots.Rule).AtRisk(pLots, pAsOf), out = [], it = all.%GetIterator()
    set soon = {"lots": 0, "units": 0, "lastExpiry": ""}, pTotal = {"lots": 0, "units": 0, "within3Days": (soon)}
    while it.%GetNext(, .lot) {
        set pTotal.lots = pTotal.lots + 1, pTotal.units = pTotal.units + lot.quantity
        if lot.daysToExpiry '> ..#SOONDAYS {
            set soon.lots = soon.lots + 1, soon.units = soon.units + lot.quantity
            if lot.expiry ] soon.lastExpiry set soon.lastExpiry = lot.expiry
        }
        if out.%Size() = ..#LISTLIMIT continue
        do out.%Push({
            "lotId": (lot.lotId), "itemId": (lot.itemId), "itemName": (pNames.%Get(lot.itemId)),
            "locationId": (lot.locationId), "quantity": (lot.quantity), "expiry": (lot.expiry),
            "daysToExpiry": (lot.daysToExpiry)
        })
    }
    if soon.lastExpiry = "" do soon.%Set("lastExpiry", "", "null")
    quit out
}

/// The lot Lots.Rule.Pick chooses for each item that has one, earliest expiry first (the first LISTLIMIT).
/// pTotal returns how many items have one.
ClassMethod UseNext(pLots As %DynamicArray, pNames As %DynamicObject, pAsOf As %Date, Output pTotal As %Integer) As %DynamicArray
{
    set pTotal = 0
    set it = pLots.%GetIterator()
    while it.%GetNext(, .lot) {
        if '$data(byItem(lot.itemId)) set byItem(lot.itemId) = []
        do byItem(lot.itemId).%Push(lot)
    }
    set item = ""
    for {
        set item = $order(byItem(item)) quit:item=""
        set lot = ##class(HolidayRush.Lots.Rule).Pick(byItem(item), pAsOf).lot
        if lot '= "" set picks(lot.daysToExpiry, item) = lot, pTotal = pTotal + 1
    }
    set out = [], d = ""
    for {
        set d = $order(picks(d)) quit:d=""
        set item = ""
        for {
            set item = $order(picks(d, item)) quit:item=""
            if out.%Size() = ..#LISTLIMIT quit
            set lot = picks(d, item)
            do out.%Push({
                "itemId": (item), "itemName": (pNames.%Get(item)), "lotId": (lot.lotId),
                "expiry": (lot.expiry), "daysToExpiry": (lot.daysToExpiry)
            })
        }
    }
    quit out
}

/// Per supplier, as of pAsOf: on-time % of the decided lines, and the lines still open past their due date.
/// Lowest on-time % first; a supplier with no decided line has a null % and comes last.
ClassMethod Suppliers(pAsOf As %Date) As %DynamicArray
{
    set it = ##class(HolidayRush.Data.Access).PurchaseOrderLines(pAsOf).%GetIterator()
    while it.%GetNext(, .r) {
        set status = ##class(HolidayRush.Timeliness).ClassifyLine(r.orderedQty, r.receivedQty, r.expectedDate, r.lastReceiptDate, pAsOf).status
        set id = r.supplierId, name(id) = r.supplierName
        if status '= "open" set counted(id) = $get(counted(id)) + 1
        if status = "onTime" set onTime(id) = $get(onTime(id)) + 1
        if status = "openLate" set overdue(id) = $get(overdue(id)) + 1
    }
    set id = ""
    for {
        set id = $order(name(id)) quit:id=""
        set rawPct = $select($get(counted(id)): $get(onTime(id)) / counted(id) * 100, 1: "")
        set pct = $select(rawPct = "": "", 1: +$fnumber(rawPct, "", 1))
        set row = {
            "supplierId": (id), "name": (name(id)), "onTimePct": (pct),
            "status": (##class(HolidayRush.Timeliness).Status(rawPct)),
            "overduePoLines": (+$get(overdue(id)))
        }
        if pct = "" do row.%Set("onTimePct", "", "null")
        set rows($select(pct = "": 101, 1: pct), id) = row
    }
    set out = [], key = ""
    for {
        set key = $order(rows(key)) quit:key=""
        set id = ""
        for {
            set id = $order(rows(key, id)) quit:id=""
            do out.%Push(rows(key, id))
        }
    }
    quit out
}

/// Late sales order lines (shipped late, or still open past the promised date) among the decided ones, and five
/// of them: the lines still open past their date first (status openLate), then those shipped late (status late),
/// each group most days late first.
ClassMethod LateSales(pAsOf As %Date) As %DynamicObject
{
    set it = ##class(HolidayRush.Data.Access).SalesOrderLines(pAsOf).%GetIterator(), counted = 0, late = 0
    while it.%GetNext(, .r) {
        set line = ##class(HolidayRush.Timeliness).ClassifyLine(r.qty, r.shippedQty, r.promisedDate, r.shippedDate, pAsOf)
        set status = line.status
        if status = "open" continue
        set counted = counted + 1
        if (status = "onTime") continue
        set late = late + 1
        set days = line.daysLate
        // Rank 1: still open past the promised date (something to chase); rank 2: shipped late.
        set worst($select(status = "openLate": 1, 1: 2), -days, r.soId, r.lineId) = {
            "soId": (r.soId), "productName": (r.productName), "promisedDate": (r.promisedDate), "daysLate": (days),
            "status": (status)
        }
    }
    set oldest = [], rank = ""
    for {
        set rank = $order(worst(rank)) quit:rank=""
        set d = ""
        for {
            set d = $order(worst(rank, d)) quit:d=""
            set so = ""
            for {
                set so = $order(worst(rank, d, so)) quit:so=""
                set line = ""
                for {
                    set line = $order(worst(rank, d, so, line)) quit:line=""
                    if oldest.%Size() < ..#OLDESTLIMIT do oldest.%Push(worst(rank, d, so, line))
                }
            }
        }
    }
    quit {"count": (late), "pct": ($select(counted: +$fnumber(late / counted * 100, "", 1), 1: 0)), "oldest": (oldest)}
}

/// Per warehouse: the live stream once it can give a forecast (Trend.HasEnoughData: two readings spanning 30 minutes
/// within 3 hours), else the demo stream, else whatever live reading there is; with 24 hourly points before its latest
/// reading and the trend forecast of that stream (HolidayRush.Humidity.Trend). `source` says which stream.
ClassMethod Humidity() As %DynamicObject
{
    set status = ##class(HolidayRush.Config).Get("humidity.sourceStatus")
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT WarehouseId, Source, MAX(ReadAt) FROM HolidayRush_Humidity.Reading GROUP BY WarehouseId, Source")
    while rs.%Next() { set latest(rs.%GetData(1), rs.%GetData(2)) = rs.%GetData(3) }
    set out = [], wh = ""
    for {
        set wh = $order(latest(wh)) quit:wh=""
        if $data(latest(wh, "live")) && ('$data(latest(wh, "demo")) || ##class(HolidayRush.Humidity.Trend).HasEnoughData(wh, "live", latest(wh, "live"))) {
            set src = "live"
        } else {
            set src = "demo"
        }
        do out.%Push(..Warehouse(wh, src, latest(wh, src)))
    }
    quit {"sourceStatus": ($select(status = "": "unknown", 1: status)), "warehouses": (out)}
}

ClassMethod Warehouse(pWarehouseId As %String, pSource As %String, pLatest As %TimeStamp) As %DynamicObject [ Private ]
{
    set from = ##class(HolidayRush.Humidity.Reading).Shift(pLatest, -##class(HolidayRush.Humidity.Reading).#WINDOWHOURS * 3600)
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ReadAt, RH, WarehouseName FROM HolidayRush_Humidity.Reading " _
        "WHERE WarehouseId = ? AND Source = ? AND ReadAt > ? AND ReadAt <= ? ORDER BY ReadAt", pWarehouseId, pSource, from, pLatest)
    // One point per clock hour: the last reading in it. The latest reading is the last point.
    while rs.%Next() {
        set hour($extract(rs.%GetData(1), 1, 13)) = rs.%GetData(1) _ "|" _ rs.%GetData(2), name = rs.%GetData(3)
        set rh = rs.%GetData(2)
    }
    set trend = [], h = ""
    for {
        set h = $order(hour(h)) quit:h=""
        do trend.%Push({"at": (..Iso($piece(hour(h), "|"))), "rh": (+$piece(hour(h), "|", 2))})
    }
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ? AND IsDemo = ? AND ClosedAt IS NULL", pWarehouseId, pSource = "demo")
    do rs.%Next()
    set row = {
        "warehouseId": (pWarehouseId), "name": ($get(name)), "rh": (+$get(rh)), "readAt": (..Iso(pLatest)),
        "source": (pSource), "threshold": (##class(HolidayRush.Humidity.Rule).#OPENABOVE), "trend24h": (trend)
    }
    set open = rs.%GetData(1) > 0
    do row.%Set("openEpisode", open, "boolean")
    // Embedded Python forecast (Humidity.Trend): hours until RH crosses 70 (or 65 with an episode open), or null.
    set trend = ##class(HolidayRush.Humidity.Trend).ForStream(pWarehouseId, pSource, pLatest, open)
    do row.%Set("trend", trend, $select($isobject(trend): "", 1: "null"))
    quit row
}

/// "2026-12-03 22:45:00[.fff]" -> "2026-12-03T22:45:00Z"
ClassMethod Iso(pTimestamp As %TimeStamp) As %String [ Private ]
{
    quit $translate($extract(pTimestamp, 1, 19), " ", "T") _ "Z"
}

}
