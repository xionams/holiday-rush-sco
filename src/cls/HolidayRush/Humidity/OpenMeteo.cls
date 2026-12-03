/// Open-Meteo client (https://open-meteo.com, no API key) and the list of sites to poll.
/// Nothing here throws: a failure is an error %Status.
Class HolidayRush.Humidity.OpenMeteo
{

/// SSL client configuration created by HolidayRush.Setup.
Parameter SSLCONFIG = "HolidayRushSSL";

Parameter DEFAULTBASEURL = "https://api.open-meteo.com";

/// Current relative humidity (%) and its UTC time (ODBC timestamp) at pLat, pLon.
ClassMethod Current(pLat As %Numeric, pLon As %Numeric, Output pRH As %Numeric, Output pTime As %TimeStamp) As %Status
{
    set pRH = "", pTime = "", sc = $$$OK
    try {
        set base = ##class(HolidayRush.Config).Get("humidity.baseUrl", ..#DEFAULTBASEURL)
        set req = ##class(%Net.HttpRequest).%New()
        set req.Timeout = 10
        if $zconvert($extract(base, 1, 8), "L") = "https://" set req.SSLConfiguration = ..#SSLCONFIG
        set url = base _ "/v1/forecast?latitude=" _ +pLat _ "&longitude=" _ +pLon _ "&current=relative_humidity_2m"
        set sc = req.Get(url)
        if $$$ISERR(sc) quit
        if req.HttpResponse.StatusCode '= 200 {
            set sc = $$$ERROR($$$GeneralError, "Open-Meteo answered HTTP " _ req.HttpResponse.StatusCode)
            quit
        }
        set body = {}.%FromJSON(req.HttpResponse.Data)
        set rh = body.current."relative_humidity_2m", time = body.current.time
        if (rh = "") || (time '? 4N1"-"2N1"-"2N1"T"2N1":"2N) {
            set sc = $$$ERROR($$$GeneralError, "Open-Meteo answer has no current relative humidity")
            quit
        }
        set pRH = rh, pTime = $translate(time, "T", " ") _ ":00"
    } catch ex {
        set sc = ex.AsStatus()
    }
    if $$$ISERR(sc) set pRH = "", pTime = ""
    quit sc
}

/// The warehouses to watch: [{warehouseId, name, latitude, longitude}]. From the data; if it has none,
/// one default site at the configured humidity.lat / humidity.lon.
ClassMethod Sites() As %DynamicArray
{
    set sites = ##class(HolidayRush.Data.Access).Warehouses()
    if sites.%Size() = 0 {
        do sites.%Push({
            "warehouseId": "WAREHOUSE", "name": "Warehouse",
            "latitude": (##class(HolidayRush.Config).Get("humidity.lat", "40.71")),
            "longitude": (##class(HolidayRush.Config).Get("humidity.lon", "-74.01"))
        })
    }
    quit sites
}

ClassMethod WarehouseName(pWarehouseId As %String) As %String
{
    set sites = ..Sites(), it = sites.%GetIterator()
    while it.%GetNext(, .site) {
        if site.warehouseId = pWarehouseId quit
    }
    quit $select($isobject($get(site)) && (site.warehouseId = pWarehouseId): site.name, 1: pWarehouseId)
}

}
