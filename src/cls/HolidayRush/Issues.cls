/// Humidity issues in SCO Issue Management (SC.Data.Issue), raised and closed in-process, as in docs/data-model.md.
/// One issue per episode, uid HR-HUM-<episode id>, so raising twice updates the issue instead of duplicating it.
Class HolidayRush.Issues
{

Parameter ACTION = "Move humidity-sensitive items (chocolate, cookies, paper packaging) to a dry zone and check them";

/// Severity is an integer, higher is more severe: 3 high (peak RH 80 or more), 2 medium.
ClassMethod Severity(pPeakRH As %Numeric) As %Integer
{
    quit $select(pPeakRH >= 80: 3, 1: 2)
}

/// Creates the episode's issue, or refreshes it (severity, peak) if it exists. Sets and saves Episode.IssueId.
ClassMethod RaiseHumidity(pEpisode As HolidayRush.Humidity.Episode) As %Status
{
    set sc = $$$OK
    try {
        set uid = "HR-HUM-" _ pEpisode.%Id()
        set issue = ##class(SC.Data.Issue).uidIndexOpen(uid)
        if '$isobject(issue) {
            set issue = ##class(SC.Data.Issue).%New()
            set issue.uid = uid
        }
        set name = ##class(HolidayRush.Humidity.OpenMeteo).WarehouseName(pEpisode.WarehouseId)
        set issue.description = $extract("High humidity at " _ name, 1, 128)
        set issue.triggerType = "externalEvent"
        set issue.impactedObjectType = "Location"
        set issue.impactedObjectId = pEpisode.WarehouseId
        set issue.issueCategory = "Humidity"
        set issue.source = $select(pEpisode.IsDemo: "demo", 1: "open-meteo")
        set issue.severity = ..Severity(pEpisode.PeakRH)
        set issue.issueData = $extract("Peak RH " _ pEpisode.PeakRH _ "% (alert above " _ ##class(HolidayRush.Humidity.Rule).#OPENABOVE _ "%, opened " _ pEpisode.OpenedAt _ " UTC). Suggested action: " _ ..#ACTION, 1, 512)
        set sc = issue.%Save()
        if $$$ISERR(sc) quit
        if pEpisode.IssueId '= uid {
            set pEpisode.IssueId = uid
            set sc = pEpisode.%Save()
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// Closes the episode's issue through SCO's CloseIssue, with a comment. pRH is the reading that ended the episode.
ClassMethod ResolveHumidity(pEpisode As HolidayRush.Humidity.Episode, pRH As %Numeric = "") As %Status
{
    set sc = $$$OK
    try {
        // Test seam: lets the tests prove that a failed close never orphans an issue. Not set in normal operation.
        if ##class(HolidayRush.Config).Get("humidity.test.failClose") {
            set sc = $$$ERROR($$$GeneralError, "Closing issue " _ pEpisode.IssueId _ " failed (humidity.test.failClose)")
            quit
        }
        if pEpisode.IssueId = "" quit
        if ..Status(pEpisode.IssueId) '= "open" quit
        set comment = $select(pRH '= "": "Humidity back to " _ pRH _ "% (below " _ ##class(HolidayRush.Humidity.Rule).#CLOSEBELOW _ "%)", 1: "Demo episode replaced")
        if '$isobject($get(%response)) set %response = ##class(%CSP.Response).%New()
        if '$isobject($get(%request)) set %request = ##class(%CSP.Request).%New()
        do ##class(SC.Core.API.KPI.IssueApiImpl).CloseIssue(pEpisode.IssueId, {"comment": (comment)}, .code)
        if ..Status(pEpisode.IssueId) '= "closed" set sc = $$$ERROR($$$GeneralError, "Issue " _ pEpisode.IssueId _ " was not closed (status code " _ $get(code) _ ")")
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// The issue's status ("" if there is no such issue), read by SQL: an object opened earlier in the process is cached.
ClassMethod Status(pIssueId As %String) As %String
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT status FROM SC_Data.Issue WHERE uid = ?", pIssueId)
    quit $select(rs.%Next(): rs.%GetData(1), 1: "")
}

}
