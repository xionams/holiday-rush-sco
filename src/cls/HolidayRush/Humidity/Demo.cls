/// The demo humidity stream: a real humid week at the warehouse, data/humid-week.csv (our own dataset; origin and
/// columns in docs/data-model.md), replayed through the alert rule so that the screen, the KPI and SCO Issue
/// Management have a history and one open episode from the first minute, even offline. The week is shifted in time
/// so that its last reading is 1 hour ago (UTC); it opens and closes four episodes and ends inside a fifth.
/// The file is read and checked by Embedded Python (ParseWeek); a malformed row fails the replay, and the image build.
Class HolidayRush.Humidity.Demo
{

/// The week's file name in the data directory.
Parameter FILENAME = "humid-week.csv";

/// The header the file must have (Open-Meteo's own names: UTC hour, relative humidity in %).
Parameter HEADER = "time,relative_humidity_2m";

ClassMethod File() As %String
{
    quit ##class(HolidayRush.Setup).Path("data") _ ..#FILENAME
}

/// Does nothing if a demo episode exists. pForce replays the week: demo issues already closed are deleted, the open
/// demo issue is closed, and the old demo episodes and readings are deleted first. pFile replaces the shipped week (tests). The file is read and checked
/// before anything is deleted, so a bad file leaves the current demo stream as it was.
ClassMethod SeedEpisode(pForce As %Boolean = 0, pFile As %String = "") As %Status
{
    set sc = $$$OK
    try {
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1")
        set exists = 0, ids = ""
        while rs.%Next() { set exists = 1, ids = ids _ $lb(rs.%GetData(1)) }
        if exists, 'pForce quit
        set sc = ..ReadWeek($select(pFile = "": ..File(), 1: pFile), .readings)
        if $$$ISERR(sc) quit
        set wh = ##class(HolidayRush.Humidity.OpenMeteo).Sites().%Get(0).warehouseId
        if pForce {
            // Demo issues closed by earlier replays or by the week itself would pile up with every replay: delete them
            // (SC_Data.Issue rows may be deleted; nothing in SCO refers to them). The open one is closed below and kept
            // until the next replay, as the record that it was replaced.
            set del = ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM SC_Data.Issue WHERE source = 'demo' AND status = 'closed' AND uid %STARTSWITH 'HR-HUM-' AND impactedObjectId = ?", wh)
            if del.%SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Deleting closed demo issues: " _ del.%Message) quit
            // Close the old issues first; an episode whose issue did not close is kept, never orphaned.
            set ptr = 0
            while $listnext(ids, ptr, id) {
                set closeSc = ##class(HolidayRush.Issues).ResolveHumidity(##class(HolidayRush.Humidity.Episode).%OpenId(id))
                if $$$ISERR(closeSc) set sc = closeSc
            }
            if $$$ISERR(sc) quit
            &sql(DELETE FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1)
            if SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Deleting the demo episodes: SQLCODE " _ SQLCODE) quit
            &sql(DELETE FROM HolidayRush_Humidity.Reading WHERE Source = 'demo')
            if SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Deleting the demo readings: SQLCODE " _ SQLCODE) quit
        }
        set now = ##class(HolidayRush.Humidity.Reading).NowUtc(), it = readings.%GetIterator()
        while it.%GetNext(, .r) {
            set at = ##class(HolidayRush.Humidity.Reading).Shift(now, -r.hoursAgo * 3600)
            do ##class(HolidayRush.Humidity.Rule).Evaluate(wh, r.rh, at, 1, .evalSc)
            if $$$ISERR(evalSc), $$$ISOK(sc) set sc = evalSc
        }
        // The result must be one open demo episode with an open issue.
        set ep = ##class(HolidayRush.Humidity.Episode).OpenFor(wh, 1)
        if '$isobject(ep) || (##class(HolidayRush.Issues).Status(ep.IssueId) '= "open") {
            if $$$ISOK(sc) set sc = $$$ERROR($$$GeneralError, "Demo week was replayed without an open episode and issue at its end")
        }
        set refreshSc = ##class(HolidayRush.BI.HumidityKPI).Refresh()
        if $$$ISERR(refreshSc), $$$ISOK(sc) set sc = refreshSc
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// Reads and checks the week (ParseWeek) into [{hoursAgo, rh}], oldest first. Any problem is an error %Status that
/// names the file and the line.
ClassMethod ReadWeek(pFile As %String, Output pReadings As %DynamicArray) As %Status
{
    set pReadings = "", sc = $$$OK
    try {
        set pReadings = [].%FromJSON(..ParseWeek(pFile, ..#HEADER))
    } catch ex {
        // A Python exception arrives as %Exception.PythonException; its text carries the ValueError message.
        set sc = $$$ERROR($$$GeneralError, "HolidayRush.Humidity.Demo: " _ pFile _ ": " _ ex.DisplayString())
    }
    quit sc
}

/// Embedded Python, standard library only. Checks every row and returns the readings as JSON, oldest first, with
/// hoursAgo counted so the last reading is 1 hour ago. Raises ValueError on: a header other than `header`, a blank
/// line, a row without exactly 2 fields, a time that is not an ISO UTC hour (YYYY-MM-DDTHH:00), an RH that is not a
/// number from 0 to 100, a row that is not exactly one hour after the one before (gap, duplicate or disorder), or
/// fewer than 2 readings.
ClassMethod ParseWeek(path As %String, header As %String) As %String [ Language = python ]
{
    import csv, json, math
    from datetime import datetime, timedelta

    name = path.rsplit("/", 1)[-1]
    rows = []
    with open(path, newline="", encoding="utf-8") as f:
        reader = csv.reader(f)
        first = next(reader, None)
        if first is None or ",".join(first).strip() != header:
            raise ValueError(f"{name} line 1: header must be '{header}', found '{','.join(first or [])}'")
        prev = None
        for row in reader:
            line = reader.line_num
            if not row:
                raise ValueError(f"{name} line {line}: blank line")
            if len(row) != 2:
                raise ValueError(f"{name} line {line}: expected 2 fields, found {len(row)}")
            ts, value = row[0].strip(), row[1].strip()
            try:
                at = datetime.strptime(ts, "%Y-%m-%dT%H:%M")
            except ValueError:
                raise ValueError(f"{name} line {line}: time '{ts}' is not YYYY-MM-DDTHH:MM (UTC)") from None
            if at.minute != 0:
                raise ValueError(f"{name} line {line}: time '{ts}' is not on the hour")
            try:
                rh = float(value)
            except ValueError:
                raise ValueError(f"{name} line {line}: relative humidity '{value}' is not a number") from None
            if math.isnan(rh) or not 0 <= rh <= 100:
                raise ValueError(f"{name} line {line}: relative humidity {value} is not from 0 to 100")
            if prev is not None and at - prev != timedelta(hours=1):
                raise ValueError(f"{name} line {line}: {ts} is not the hour after {prev:%Y-%m-%dT%H:%M}")
            prev = at
            rows.append(int(rh) if rh.is_integer() else rh)
    if len(rows) < 2:
        raise ValueError(f"{name}: at least 2 readings are needed, found {len(rows)}")
    n = len(rows)
    return json.dumps([{"hoursAgo": n - i, "rh": rh} for i, rh in enumerate(rows)])
}

}
