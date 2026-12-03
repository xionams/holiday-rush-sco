/// Next-expiring lot rule (FEFO with a 21-day safety window). Pure: no SQL, no clock.
/// Lots are %DynamicObjects with lotId, quantity and expiry ("YYYY-MM-DD" or ""); inputs are never modified.
Class HolidayRush.Lots.Rule
{

/// Lots expiring within this many days of asOf are too close to ship.
Parameter WindowDays = 21;

/// Order: stock > 0, then expiry > asOf, then expiry > asOf + 21, then earliest expiry
/// (ties: larger quantity, then lotId ascending). A lot is counted once, under its first failing check
/// (noStock, noExpiry, expired, within3Weeks). Returns {"lot": lot + daysToExpiry | null, "excluded": {...}}.
ClassMethod Pick(pLots As %DynamicArray, pAsOf As %Date) As %DynamicObject
{
    set excluded = {"expired": 0, "within3Weeks": 0, "noStock": 0, "noExpiry": 0}
    set best = "", bestDays = "", it = pLots.%GetIterator()
    while it.%GetNext(.k, .lot) {
        set days = ..DaysToExpiry(lot, pAsOf)
        if lot.quantity '> 0 { do ..Count(excluded, "noStock") continue }
        if days = "" { do ..Count(excluded, "noExpiry") continue }
        if days '> 0 { do ..Count(excluded, "expired") continue }
        if days '> ..#WindowDays { do ..Count(excluded, "within3Weeks") continue }
        if (best = "") || ..Better(lot, days, best, bestDays) { set best = lot, bestDays = days }
    }
    set result = {"lot": null, "excluded": (excluded)}
    if best '= "" do result.%Set("lot", ..WithDays(best, bestDays))
    quit result
}

/// Lots with stock that expire after asOf but within the window, earliest expiry first
/// (ties as in Pick). Each is a copy with daysToExpiry.
ClassMethod AtRisk(pLots As %DynamicArray, pAsOf As %Date) As %DynamicArray
{
    set it = pLots.%GetIterator(), n = 0
    while it.%GetNext(.k, .lot) {
        set days = ..DaysToExpiry(lot, pAsOf)
        if lot.quantity '> 0 continue
        if days = "" continue
        if (days '> 0) || (days > ..#WindowDays) continue
        set n = n + 1, rows(n) = lot, rowDays(n) = days
    }
    // selection by repeated Better: lists are small (one item's lots)
    set out = []
    while n > 0 {
        set bi = ""
        set i = ""
        for {
            set i = $order(rows(i))
            if i = "" quit
            if (bi = "") || ..Better(rows(i), rowDays(i), rows(bi), rowDays(bi)) set bi = i
        }
        do out.%Push(..WithDays(rows(bi), rowDays(bi)))
        kill rows(bi), rowDays(bi)
        set n = n - 1
    }
    quit out
}

/// Whole days from asOf to the lot's expiry; "" when it has none.
ClassMethod DaysToExpiry(pLot As %DynamicObject, pAsOf As %Date) As %Integer [ Private ]
{
    set expiry = pLot.expiry
    if expiry = "" quit ""
    quit $zdateh(expiry, 3) - pAsOf
}

/// Is lot a preferred over lot b: earlier expiry, then larger quantity, then lower lotId.
ClassMethod Better(pA As %DynamicObject, pDaysA As %Integer, pB As %DynamicObject, pDaysB As %Integer) As %Boolean [ Private ]
{
    if pDaysA '= pDaysB quit pDaysA < pDaysB
    if pA.quantity '= pB.quantity quit pA.quantity > pB.quantity
    quit pB.lotId ] pA.lotId
}

ClassMethod WithDays(pLot As %DynamicObject, pDays As %Integer) As %DynamicObject [ Private ]
{
    set copy = {}.%FromJSON(pLot.%ToJSON())
    do copy.%Set("daysToExpiry", pDays, "number")
    quit copy
}

ClassMethod Count(pExcluded As %DynamicObject, pKey As %String) [ Private ]
{
    do pExcluded.%Set(pKey, pExcluded.%Get(pKey) + 1, "number")
}

}
