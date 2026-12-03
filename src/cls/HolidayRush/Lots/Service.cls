/// Next-expiring lot for an item: the data access layer feeding the lot rule.
Class HolidayRush.Lots.Service
{

/// pFound is 0 when the item is unknown (the result is then ""), else 1 with Rule.Pick's result.
ClassMethod NextLot(pItemId As %String, pAsOf As %Date, Output pFound As %Boolean) As %DynamicObject
{
    set pFound = ##class(HolidayRush.Data.Access).ItemExists(pItemId)
    quit:'pFound ""
    quit ##class(HolidayRush.Lots.Rule).Pick(##class(HolidayRush.Data.Access).LotsForItem(pItemId), pAsOf)
}

/// Why no lot qualifies, as a short sentence built from Rule.Pick's "excluded" counts (nonzero ones only),
/// e.g. "No lot qualifies: 2 expire within 3 weeks, 1 expired." With no lots at all: "No stock on hand for this item."
ClassMethod Reason(pExcluded As %DynamicObject) As %String
{
    set parts = ""
    set it = $listbuild($listbuild("within3Weeks", " expire within 3 weeks"), $listbuild("expired", " expired"),
        $listbuild("noExpiry", " without an expiry date"), $listbuild("noStock", " without stock"))
    for i = 1:1:$listlength(it) {
        set spec = $list(it, i), n = +pExcluded.%Get($list(spec, 1))
        if n set parts = parts _ $select(parts = "": "", 1: ", ") _ n _ $list(spec, 2)
    }
    if parts = "" quit "No stock on hand for this item."
    quit "No lot qualifies: " _ parts _ "."
}

}
