/// Interactive API documentation for any %CSP.REST dispatch class (Community Idea DPI-I-767,
/// https://ideas.intersystems.com/ideas/DPI-I-767). Extend this class in place of %CSP.REST and the web application
/// answers, with no change to its UrlMap:
/// <ul>
/// <li>GET &lt;app&gt;/openapi.json: an OpenAPI 3 document. Its paths are generated at compile time from the class's
/// UrlMap (one entry per Route and method; :name becomes {name}); where the spec file (OpenAPIFile) documents a route,
/// that operation is used as written. A spec file path that is not a route is left out. servers is set to the
/// application path, so "Try it out" calls the host and port the page came from.</li>
/// <li>GET &lt;app&gt;/docs: a Swagger UI page over that document, loading swagger-ui-dist from SWAGGERUIPATH (static
/// files on the same server: no CDN, works offline). Only GET is enabled in "Try it out".</li>
/// </ul>
/// The two URLs are answered in OnPreDispatch, before the UrlMap; a subclass that overrides OnPreDispatch must call
/// ##super(). Map (Forward) entries of the UrlMap are not listed. The routes run with the application's own
/// authentication and roles: nothing is granted here.
Class HolidayRush.API.Docs Extends %CSP.REST [ Abstract ]
{

/// URL folder (with a trailing slash) that serves swagger-ui-bundle.js and swagger-ui.css from swagger-ui-dist.
Parameter SWAGGERUIPATH = "/sam/apidocs/";

/// OpenAPI document (JSON) whose operations document the routes; empty: generated from the UrlMap only.
/// Override OpenAPIFile() when the path is computed.
Parameter OPENAPIFILE;

/// The routes of the class's UrlMap, then the two routes of this class: [{"path", "method", "call"}], path in
/// OpenAPI form, method in lower case. Generated at compile time with %CSP.REST's own UrlMap parser.
ClassMethod Routes() As %DynamicArray [ CodeMode = objectgenerator ]
{
    do %code.WriteLine(" set r = []")
    if '%compiledclass.Abstract {
        set sc = ##class(%CSP.REST).ParseUrlMap(%class.Name, .routes)
        if $$$ISERR(sc) quit sc
        for i = 1:1:$get(routes) {
            set route = $get(routes(i))
            if '$isobject(route) || (route.type '= "R") continue
            // /items/:itemId/next-lot -> /items/{itemId}/next-lot
            set url = route.url, path = ""
            for j = 1:1:$length(url, "/") {
                set seg = $piece(url, "/", j)
                set $piece(path, "/", j) = $select($extract(seg) = ":": "{" _ $extract(seg, 2, *) _ "}", 1: seg)
            }
            set it = route.verbs.%GetIterator()
            while it.%GetNext(, .verb) {
                if verb = "OPTIONS" continue
                set entry = {"path": (path), "method": ($zconvert(verb, "L")), "call": (route.call)}
                do %code.WriteLine(" do r.%Push(##class(%DynamicObject).%FromJSON(""" _ $replace(entry.%ToJSON(), """", """""") _ """))")
            }
        }
    }
    do %code.WriteLine(" do r.%Push({""path"": ""/openapi.json"", ""method"": ""get"", ""call"": ""OpenAPIDocument""})")
    do %code.WriteLine(" do r.%Push({""path"": ""/docs"", ""method"": ""get"", ""call"": ""DocsPage""})")
    do %code.WriteLine(" quit r")
    quit $$$OK
}

/// The spec file's path (default: the OPENAPIFILE parameter).
ClassMethod OpenAPIFile() As %String
{
    quit ..#OPENAPIFILE
}

/// The spec file as a dynamic object, or {} if there is none or it cannot be read.
ClassMethod OpenAPIBase() As %DynamicObject
{
    set file = ..OpenAPIFile()
    if (file = "") || '##class(%File).Exists(file) quit {}
    try {
        set stream = ##class(%Stream.FileCharacter).%New()
        set stream.TranslateTable = "UTF8"
        $$$ThrowOnError(stream.LinkToFile(file))
        set base = ##class(%DynamicAbstractObject).%FromJSON(stream)
    } catch {
        set base = {}
    }
    quit base
}

/// The OpenAPI document served at /openapi.json. pServer: the application path (no trailing slash).
ClassMethod OpenAPI(pServer As %String = "") As %DynamicObject
{
    set base = ..OpenAPIBase()
    set spec = base.%ToJSON()
    set spec = ##class(%DynamicObject).%FromJSON(spec)   // a copy: the base is not changed
    if spec.openapi = "" set spec.openapi = "3.0.3"
    if '$isobject(spec.info) set spec.info = {"title": ($classname()), "version": "1"}
    if pServer '= "" set spec.servers = [{"url": (pServer)}]
    set documented = $select($isobject(base.paths): base.paths, 1: {})
    set paths = {}
    set it = ..Routes().%GetIterator()
    while it.%GetNext(, .r) {
        set op = ""
        if $isobject(documented.%Get(r.path)) set op = documented.%Get(r.path).%Get(r.method)
        if '$isobject(op) set op = ..GeneratedOperation(r)
        if '$isobject(paths.%Get(r.path)) do paths.%Set(r.path, {})
        do paths.%Get(r.path).%Set(r.method, op)
    }
    set spec.paths = paths
    quit spec
}

/// The operation listed for a route that the spec file does not document.
ClassMethod GeneratedOperation(pRoute As %DynamicObject) As %DynamicObject [ Private ]
{
    if pRoute.call = "OpenAPIDocument" {
        quit {"summary": "This OpenAPI document", "operationId": "openapi", "responses": {"200": {"description": "OpenAPI 3 document (JSON)."}}}
    }
    if pRoute.call = "DocsPage" {
        quit {"summary": "Interactive documentation (Swagger UI)", "operationId": "docs", "responses": {"200": {"description": "HTML page.", "content": {"text/html": {}}}}}
    }
    set op = {"summary": (pRoute.method _ " " _ pRoute.path), "operationId": (pRoute.call), "responses": {"200": {"description": "OK"}}}
    set params = [], path = pRoute.path
    for i = 1:1:$length(path, "{") - 1 {
        set name = $piece($piece(path, "{", i + 1), "}", 1)
        do params.%Push({"name": (name), "in": "path", "required": true, "schema": {"type": "string"}})
    }
    if params.%Size() set op.parameters = params
    quit op
}

/// The Swagger UI page. pApp: the application path with its trailing slash (%request.Application).
ClassMethod DocsHTML(pApp As %String) As %String
{
    set ui = ..#SWAGGERUIPATH
    set title = ..OpenAPIBase().info
    set title = $select($isobject(title) && (title.title '= ""): title.title, 1: $classname())
    set url = $replace($extract([(pApp _ "openapi.json")].%ToJSON(), 2, *-1), "</", "<\/")
    set nl = $char(10)
    quit "<!DOCTYPE html>" _ nl _ "<html lang=""en"">" _ nl _ "<head>" _ nl _
        "<meta charset=""utf-8"">" _ nl _
        "<title>" _ $zconvert(title, "O", "HTML") _ "</title>" _ nl _
        "<link rel=""stylesheet"" href=""" _ ui _ "swagger-ui.css"">" _ nl _
        "</head>" _ nl _ "<body>" _ nl _
        "<div id=""swagger-ui""></div>" _ nl _
        "<script src=""" _ ui _ "swagger-ui-bundle.js""></script>" _ nl _
        "<script>" _ nl _
        "window.ui = SwaggerUIBundle({ url: " _ url _ ", dom_id: ""#swagger-ui"", validatorUrl: null, " _
        "supportedSubmitMethods: [""get""], tryItOutEnabled: true, deepLinking: true });" _ nl _
        "</script>" _ nl _ "</body>" _ nl _ "</html>" _ nl
}

/// Answers GET /openapi.json and GET /docs (405 for another method); any other URL goes on to the UrlMap.
ClassMethod OnPreDispatch(pUrl As %String, pMethod As %String, ByRef pContinue As %Boolean) As %Status
{
    if (pUrl '= "/openapi.json") && (pUrl '= "/docs") quit $$$OK
    set pContinue = 0
    if pMethod '= "GET" quit ..ReportHttpStatusCode(..#HTTP405METHODNOTALLOWED)
    set app = $select($isobject($get(%request)): %request.Application, 1: "/")
    if pUrl = "/docs" {
        set %response.ContentType = "text/html"
        set %response.CharSet = "utf-8"
        write ..DocsHTML(app)
    } else {
        set %response.ContentType = "application/json"
        set %response.CharSet = "utf-8"
        do ..OpenAPI($select($extract(app, *) = "/": $extract(app, 1, *-1), 1: app)).%ToJSON()
    }
    quit $$$OK
}

}
