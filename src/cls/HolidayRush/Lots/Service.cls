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

}
