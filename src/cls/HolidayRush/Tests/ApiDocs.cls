/// Interactive API docs (Community Idea DPI-I-767): HolidayRush.API.Docs gives a %CSP.REST dispatch class
/// GET /openapi.json and GET /docs. The HTTP answers themselves are checked by scripts/smoke.sh.
Class HolidayRush.Tests.ApiDocs Extends %UnitTest.TestCase
{

Parameter API = "HolidayRush.API.v1";

/// The route list is generated at compile time from the class's UrlMap, plus the two routes of the mixin.
Method TestRoutesComeFromTheUrlMap()
{
    set routes = $classmethod(..#API, "Routes")
    set got = ""
    set it = routes.%GetIterator()
    while it.%GetNext(, .r) { set got = got _ $lb(r.method _ " " _ r.path) }
    set want = $lb("get /health", "get /items/{itemId}/next-lot", "get /morning", "get /issues/{issueId}", "get /openapi.json", "get /docs")
    do $$$AssertEquals($listtostring(got, ", "), $listtostring(want, ", "), "UrlMap routes in order, then the docs routes")
    // Cross-check against IRIS's own parser of the same UrlMap.
    do ##class(%CSP.REST).ParseUrlMap(..#API, .parsed)
    do $$$AssertEquals(routes.%Size(), $get(parsed) + 2, "one route per UrlMap entry, plus /openapi.json and /docs")
}

/// docs/openapi.yaml (built into openapi.json by the image's node stage) documents every route of the UrlMap and
/// no other: the served spec has exactly the routes, each with the documented operation.
Method TestServedSpecListsEveryRoute()
{
    set base = $classmethod(..#API, "OpenAPIBase")
    do $$$AssertTrue($isobject(base.paths), "the spec file has paths (" _ $classmethod(..#API, "OpenAPIFile") _ ")")
    quit:'$isobject(base.paths)
    set spec = $classmethod(..#API, "OpenAPI", "/api/holidayrush/v1")
    do $$$AssertEquals($e(spec.openapi, 1, 2), "3.", "OpenAPI 3")
    do $$$AssertEquals(spec.servers.%Get(0).url, "/api/holidayrush/v1", "server is the application path, so Try it out hits this host and port")
    set it = $classmethod(..#API, "Routes").%GetIterator(), n = 0
    while it.%GetNext(, .r) {
        set documented = base.paths.%Get(r.path)
        do $$$AssertTrue($isobject(documented) && $isobject(documented.%Get(r.method)), "openapi.yaml documents " _ r.method _ " " _ r.path)
        set op = spec.paths.%Get(r.path)
        do $$$AssertTrue($isobject(op) && $isobject(op.%Get(r.method)), "served spec lists " _ r.method _ " " _ r.path)
        if $isobject(documented) && $isobject(op) do $$$AssertEquals(op.%Get(r.method).operationId, documented.%Get(r.method).operationId, "served operation is the documented one: " _ r.path)
        set paths(r.path) = ""
    }
    set it = base.paths.%GetIterator()
    while it.%GetNext(.p) { do $$$AssertTrue($data(paths(p)), "openapi.yaml path " _ p _ " is a route of the UrlMap") }
    set it = spec.paths.%GetIterator()
    while it.%GetNext(.p) { do $$$AssertTrue($data(paths(p)), "served path " _ p _ " is a route") }
}

/// Any dispatch class that extends the mixin gets a spec, even with no spec file: generated from its UrlMap.
Method TestAnotherAppGetsAGeneratedSpec()
{
    set spec = ##class(HolidayRush.Tests.DocsSample).OpenAPI("/api/sample")
    do $$$AssertEquals(spec.servers.%Get(0).url, "/api/sample", "server")
    do $$$AssertEquals(spec.info.title, "HolidayRush.Tests.DocsSample", "title defaults to the class name")
    set get = spec.paths.%Get("/things/{thingId}").get
    do $$$AssertTrue($isobject(get), "GET /things/{thingId} listed")
    quit:'$isobject(get)
    do $$$AssertEquals(get.operationId, "Thing", "operationId is the Call")
    do $$$AssertEquals(get.parameters.%Get(0).name _ " " _ get.parameters.%Get(0).in _ " " _ get.parameters.%Get(0).required, "thingId path 1", "path parameter")
    do $$$AssertTrue($isobject(spec.paths.%Get("/things").post), "POST /things listed")
    do $$$AssertTrue($isobject(spec.paths.%Get("/docs").get) && $isobject(spec.paths.%Get("/openapi.json").get), "the mixin documents its own two routes")
}

/// The page loads Swagger UI from our own static files, never from the internet, and only allows GET.
Method TestDocsPageIsOffline()
{
    set html = $classmethod(..#API, "DocsHTML", "/api/holidayrush/v1/")
    set ui = $parameter(..#API, "SWAGGERUIPATH")
    do $$$AssertEquals(ui, "/sam/apidocs/", "Swagger UI is served by /sam")
    do $$$AssertTrue(html [ ("src=""" _ ui _ "swagger-ui-bundle.js"""), "loads the bundle from " _ ui)
    do $$$AssertTrue(html [ ("href=""" _ ui _ "swagger-ui.css"""), "loads the stylesheet from " _ ui)
    do $$$AssertTrue(html [ """/api/holidayrush/v1/openapi.json""", "reads the spec of this application")
    do $$$AssertTrue(html [ "validatorUrl: null", "no call to the online validator")
    do $$$AssertTrue(html [ "supportedSubmitMethods: [""get""]", "Try it out sends GET only")
    do $$$AssertTrue('(html [ "http://") && '(html [ "https://"), "no absolute URL in the page")
    set dir = ##class(HolidayRush.Setup).Path("web") _ "apidocs/"
    for f = "swagger-ui-bundle.js", "swagger-ui.css", "openapi.json", "LICENSE" {
        do $$$AssertTrue(##class(%File).Exists(dir _ f), dir _ f _ " exists")
    }
}

/// The mixin answers only its own two URLs; everything else goes on to the UrlMap.
Method TestOtherUrlsReachTheUrlMap()
{
    set continue = 1
    set sc = $classmethod(..#API, "OnPreDispatch", "/health", "GET", .continue)
    do $$$AssertStatusOK(sc, "status OK")
    do $$$AssertEquals(continue, 1, "/health continues to the UrlMap")
    set continue = 1
    set sc = $classmethod(..#API, "OnPreDispatch", "/docsx", "GET", .continue)
    do $$$AssertEquals(continue, 1, "/docsx continues to the UrlMap")
}

}
