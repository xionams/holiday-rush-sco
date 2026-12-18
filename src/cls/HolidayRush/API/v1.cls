/// Next-Expiring Lot API, version 1 (the dispatch class of the web application /api/holidayrush/v1).
/// Thin by design: parsing and routing here, the rule in HolidayRush.Lots.Service, dates in HolidayRush.Config.
/// Every response, errors included, is JSON (except the Swagger UI page at /docs); an unexpected error is logged and
/// answered as {"error":"internal error"}. Extends HolidayRush.API.Docs (Community Idea DPI-I-767): GET /openapi.json
/// serves docs/openapi.yaml (converted to JSON by the image's node stage) and GET /docs is Swagger UI over it.
Class HolidayRush.API.v1 Extends HolidayRush.API.Docs
{

Parameter CONTENTTYPE = "application/json";

Parameter CHARSET = "utf-8";

/// Same origin only: no CORS headers are ever sent.
Parameter HandleCorsRequest = 0;

Parameter UseSession = 0;

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/health" Method="GET" Call="Health"/>
<Route Url="/items/:itemId/next-lot" Method="GET" Call="NextLot"/>
<Route Url="/morning" Method="GET" Call="Morning"/>
<Route Url="/issues/:issueId" Method="GET" Call="IssueById"/>
</Routes>
}

/// docs/openapi.yaml as JSON, written next to the built screen by web/scripts/apidocs.mjs.
ClassMethod OpenAPIFile() As %String
{
    quit ##class(HolidayRush.Setup).Path("web") _ "apidocs/openapi.json"
}

ClassMethod Health() As %Status
{
    quit ..Guard("DoHealth")
}

ClassMethod NextLot(pItemId As %String) As %Status
{
    quit ..Guard("DoNextLot", pItemId)
}

ClassMethod Morning() As %Status
{
    quit ..Guard("DoMorning")
}

ClassMethod IssueById(pIssueId As %String) As %Status
{
    quit ..Guard("DoIssue", pIssueId)
}

ClassMethod DoHealth() As %Status
{
    write {"status": "ok", "businessDate": ($zdate(##class(HolidayRush.Config).BusinessDate(), 3))}.%ToJSON()
    quit $$$OK
}

ClassMethod DoNextLot(pItemId As %String) As %Status
{
    if '##class(HolidayRush.Config).ParseAsOf($get(%request.Data("asOf", 1)), .asOf) {
        quit ..Fail(400, "invalid asOf, expected YYYY-MM-DD")
    }
    set res = ##class(HolidayRush.Lots.Service).NextLot(pItemId, asOf, .found)
    if 'found quit ..Fail(404, "item not found", {"itemId": (pItemId)})
    set body = {"itemId": (pItemId), "asOf": ($zdate(asOf, 3))}
    // A JSON null reads back as "" from .lot, so the type is carried over explicitly.
    do body.%Set("lot", res.lot, $select(res.%GetTypeOf("lot") = "null": "null", 1: ""))
    do body.%Set("excluded", res.excluded)
    if res.%GetTypeOf("lot") = "null" do body.%Set("reason", ##class(HolidayRush.Lots.Service).Reason(res.excluded))
    write body.%ToJSON()
    quit $$$OK
}

ClassMethod DoMorning() As %Status
{
    if '##class(HolidayRush.Config).ParseAsOf($get(%request.Data("asOf", 1)), .asOf) {
        quit ..Fail(400, "invalid asOf, expected YYYY-MM-DD")
    }
    write ##class(HolidayRush.API.Morning).Build(asOf).%ToJSON()
    quit $$$OK
}

ClassMethod DoIssue(pIssueId As %String) As %Status
{
    set issue = ##class(HolidayRush.Data.Access).Issue(pIssueId)
    if issue = "" quit ..Fail(404, "issue not found", {"issueId": (pIssueId)})
    write issue.%ToJSON()
    quit $$$OK
}

/// Runs a handler; an exception is logged (IRIS application error log) and becomes a bare 500, with no detail.
ClassMethod Guard(pMethod As %String, pArgs...) As %Status
{
    set sc = $$$OK
    try {
        set sc = $classmethod($classname(), pMethod, pArgs...)
    } catch ex {
        do ex.Log()
        set sc = ..Fail(500, "internal error")
    }
    quit sc
}

/// Writes a JSON error body with the status code. Returns OK: the response is complete.
ClassMethod Fail(pCode As %Integer, pMessage As %String, pExtra As %DynamicObject = "") As %Status [ Private ]
{
    set %response.Status = ..StatusLine(pCode)
    set %response.ContentType = ..#CONTENTTYPE
    set body = {"error": (pMessage)}
    if pExtra '= "" {
        set it = pExtra.%GetIterator()
        while it.%GetNext(.k, .v) { do body.%Set(k, v) }
    }
    write body.%ToJSON()
    quit $$$OK
}

ClassMethod StatusLine(pCode As %Integer) As %String [ Private ]
{
    quit $case(pCode, 400: ..#HTTP400BADREQUEST, 404: ..#HTTP404NOTFOUND, 405: ..#HTTP405METHODNOTALLOWED, 500: ..#HTTP500INTERNALSERVERERROR, : pCode)
}

/// Framework errors (no such route, wrong method, errors outside our handlers) also answer in JSON.
ClassMethod ReportHttpStatusCode(pHttpStatus, pSC As %Status = {$$$OK}) As %Status
{
    set %response.Status = pHttpStatus
    set %response.ContentType = ..#CONTENTTYPE
    set code = +pHttpStatus
    if code '< 500 {
        if pSC '= $$$OK do ##class(%Exception.StatusException).CreateFromStatus(pSC).Log()
        write {"error": "internal error"}.%ToJSON()
    } else {
        write {"error": ($case(code, 404: "not found", 405: "method not allowed", 400: "bad request", : "error"))}.%ToJSON()
    }
    quit $$$OK
}

}
