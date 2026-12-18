/// A minimal dispatch class with no spec file, used by Tests.ApiDocs to show that any %CSP.REST class gets
/// /docs and /openapi.json by extending HolidayRush.API.Docs. Not a web application; never dispatched.
Class HolidayRush.Tests.DocsSample Extends HolidayRush.API.Docs
{

XData UrlMap [ XMLNamespace = "http://www.intersystems.com/urlmap" ]
{
<Routes>
<Route Url="/things/:thingId" Method="GET" Call="Thing"/>
<Route Url="/things" Method="POST" Call="AddThing"/>
</Routes>
}

ClassMethod Thing(pThingId As %String) As %Status
{
    quit $$$OK
}

ClassMethod AddThing() As %Status
{
    quit $$$OK
}

}
