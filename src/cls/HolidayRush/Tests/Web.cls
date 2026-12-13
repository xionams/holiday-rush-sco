/// The static web application /sam that serves Sam's Morning (built by the Dockerfile's node stage).
Class HolidayRush.Tests.Web Extends %UnitTest.TestCase
{

/// Unauthenticated, static files only: no dispatch class, no roles added, so it reads nothing from any database.
Method TestSamAppServesStaticFilesOnly()
{
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupWeb(), "SetupWeb()")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupWeb(), "SetupWeb() again")
    set name = ##class(HolidayRush.Setup).#WEBAPP
    do $$$AssertEquals(name, "/sam", "app name")
    do $$$AssertStatusOK(..App(name, .a), "Get " _ name)
    do $$$AssertEquals($get(a("Enabled")), 1, "Enabled")
    do $$$AssertEquals($get(a("Path")), ##class(HolidayRush.Setup).Path("web"), "Path")
    do $$$AssertEquals($get(a("ServeFiles")), 1, "ServeFiles")
    do $$$AssertEquals($get(a("AutheEnabled")), 64, "unauthenticated only")
    do $$$AssertEquals($get(a("MatchRoles")), "", "no roles added")
    do $$$AssertEquals($get(a("DispatchClass")), "", "no dispatch class")
    do $$$AssertEquals($get(a("DeepSeeEnabled")), 0, "DeepSee off")
    do $$$AssertEquals($get(a("InbndWebServicesEnabled")), 0, "web services off")
    do $$$AssertEquals($get(a("CSPZENEnabled")), 0, "CSP/ZEN off")
    do $$$AssertEquals($get(a("HyperEvent")), 0, "hyperevents off")
}

/// SCO's CSP application serves the dashboard viewer: DeepSee must be on there, or the viewer URL is Forbidden.
/// SetupDeepSee changes that flag only.
Method TestDashboardAppHasDeepSeeEnabled()
{
    set name = ##class(HolidayRush.Setup).#CSPAPP
    do $$$AssertEquals(name, "/csp/sc", "app name")
    do $$$AssertStatusOK(..App(name, .before), "Get " _ name)
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupDeepSee(), "SetupDeepSee()")
    do $$$AssertStatusOK(##class(HolidayRush.Setup).SetupDeepSee(), "SetupDeepSee() again")
    do $$$AssertStatusOK(..App(name, .a), "Get " _ name)
    do $$$AssertEquals($get(a("DeepSeeEnabled")), 1, "DeepSee on")
    set p = ""
    for {
        set p = $order(a(p))
        quit:p=""
        if p = "DeepSeeEnabled" continue
        if $get(before(p)) '= a(p) do $$$AssertFailure(p _ " changed: " _ $get(before(p)) _ " -> " _ a(p))
    }
    do $$$AssertEquals($get(a("AutheEnabled")), $get(before("AutheEnabled")), "authentication unchanged")
    do $$$AssertEquals($get(a("MatchRoles")), $get(before("MatchRoles")), "roles unchanged")
}

/// The image carries the built screen: index.html and the script it loads.
Method TestBuiltFilesArePresent()
{
    set dir = ##class(HolidayRush.Setup).Path("web")
    do $$$AssertTrue(##class(%File).Exists(dir _ "index.html"), dir _ "index.html exists")
    set html = ##class(%Stream.FileCharacter).%New()
    do html.LinkToFile(dir _ "index.html")
    set text = html.Read(100000)
    do $$$AssertTrue(text [ "<div id=""root""></div>", "index.html has the app root")
    set script = $piece($piece(text, "src=""/sam/assets/", 2), """", 1)
    do $$$AssertTrue(script '= "", "index.html loads a script from /sam/assets/")
    do $$$AssertTrue(##class(%File).Exists(dir _ "assets/" _ script), "assets/" _ script _ " exists")
}

ClassMethod App(name As %String, Output props) As %Status
{
    new $namespace
    set $namespace = "%SYS"
    quit ##class(Security.Applications).Get(name, .props)
}

}
