/// Adds the humidity poll to SCO's own production (a namespace runs one production, so we do not make a second).
/// Idempotent: the item is added only if it is absent.
Class HolidayRush.Humidity.ProductionItem
{

Parameter PRODUCTION = "SC.Core.BP.SCDefaultProduction";

Parameter ITEMNAME = "HolidayRush Humidity Poll";

/// Adds (if absent) the PollService host, enabled, CallInterval 600. If the production is running and pUpdateLive is 1
/// it is updated live; otherwise it picks the item up when it next starts (the image build passes 0, so it never polls).
ClassMethod Add(pUpdateLive As %Boolean = 1) As %Status
{
    set sc = $$$OK
    try {
        set prod = ##class(Ens.Config.Production).%OpenId(..#PRODUCTION)
        if '$isobject(prod) set sc = $$$ERROR($$$GeneralError, "Production " _ ..#PRODUCTION _ " not found") quit
        if ..Find(prod) = 0 {
            set item = ##class(Ens.Config.Item).%New()
            set item.Name = ..#ITEMNAME, item.ClassName = "HolidayRush.Humidity.PollService"
            set item.Enabled = 1, item.PoolSize = 1, item.Category = "HolidayRush"
            set item.Comment = "Polls Open-Meteo for humidity at each warehouse and raises SCO issues"
            set sc = item.Settings.Insert(..Setting("Adapter", "CallInterval", 600))
            if $$$ISERR(sc) quit
            set sc = prod.Items.Insert(item)
            if $$$ISERR(sc) quit
            set sc = prod.%Save()
            if $$$ISERR(sc) quit
            if pUpdateLive, ##class(Ens.Director).IsProductionRunning(..#PRODUCTION) set sc = ##class(Ens.Director).UpdateProduction()
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// Removes the item (used by tests and for uninstall).
ClassMethod Remove() As %Status
{
    set sc = $$$OK
    try {
        set prod = ##class(Ens.Config.Production).%OpenId(..#PRODUCTION)
        if '$isobject(prod) quit
        set i = ..Find(prod)
        if i = 0 quit
        do prod.Items.RemoveAt(i)
        set sc = prod.%Save()
        if $$$ISOK(sc), ##class(Ens.Director).IsProductionRunning(..#PRODUCTION) set sc = ##class(Ens.Director).UpdateProduction()
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// The item's position in the production, 0 if absent.
ClassMethod Find(pProduction As Ens.Config.Production) As %Integer [ Private ]
{
    set found = 0
    for i = 1:1:pProduction.Items.Count() {
        if pProduction.Items.GetAt(i).Name = ..#ITEMNAME set found = i quit
    }
    quit found
}

ClassMethod Setting(pTarget As %String, pName As %String, pValue As %String) As Ens.Config.Setting [ Private ]
{
    set s = ##class(Ens.Config.Setting).%New()
    set s.Target = pTarget, s.Name = pName, s.Value = pValue
    quit s
}

}
