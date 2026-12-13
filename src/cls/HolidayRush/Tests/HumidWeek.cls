/// Our own dataset data/humid-week.csv: its Embedded Python reader (Humidity.Demo:ReadWeek) and its replay as the
/// demo stream. The reader fails loudly on any malformed row, like the CrunchCo CSV load.
Class HolidayRush.Tests.HumidWeek Extends %UnitTest.TestCase
{

Property Dir As %String;

Method OnBeforeAllTests() As %Status
{
    set ..Dir = ##class(%File).NormalizeDirectory(##class(%File).TempFilename("hrweek"))
    quit $select(##class(%File).CreateDirectoryChain(..Dir): $$$OK, 1: $$$ERROR($$$GeneralError, "cannot create " _ ..Dir))
}

Method OnAfterAllTests() As %Status
{
    do ##class(%File).RemoveDirectoryTree(..Dir)
    quit $$$OK
}

/// Writes pLines ($list) to a file in the temp dir and returns its path.
Method File(pName As %String, pLines As %List) As %String
{
    set path = ..Dir _ pName, f = ##class(%Stream.FileCharacter).%New()
    do f.LinkToFile(path)
    set ptr = 0
    while $listnext(pLines, ptr, line) { do f.WriteLine(line) }
    do f.%Save()
    quit path
}

/// The error text of reading pLines, "" if it read fine.
Method Error(pName As %String, pLines As %List) As %String
{
    set sc = ##class(HolidayRush.Humidity.Demo).ReadWeek(..File(pName, pLines), .readings)
    quit $select($$$ISOK(sc): "", 1: $system.Status.GetErrorText(sc))
}

/// The reader is a real Embedded Python method.
Method TestParserIsEmbeddedPython()
{
    set m = ##class(%Dictionary.CompiledMethod).%OpenId("HolidayRush.Humidity.Demo||ParseWeek")
    do $$$AssertTrue($isobject(m), "Demo.ParseWeek exists")
    do $$$AssertEquals($zconvert(m.Language, "L"), "python", "Demo.ParseWeek language")
}

/// The committed file: 168 hourly readings, 2025-12-01 08:00 to 2025-12-08 07:00 UTC, replayed to end 1 hour ago.
Method TestTheCommittedWeekReads()
{
    set sc = ##class(HolidayRush.Humidity.Demo).ReadWeek(##class(HolidayRush.Humidity.Demo).File(), .r)
    do $$$AssertStatusOK(sc, "data/humid-week.csv reads")
    quit:'sc
    do $$$AssertEquals(r.%Size(), 168, "a week of hourly readings")
    do $$$AssertEquals(r.%Get(0).hoursAgo, 168, "first reading 168 h ago")
    do $$$AssertEquals(r.%Get(0).rh, 64, "first RH")
    do $$$AssertEquals(r.%Get(167).hoursAgo, 1, "last reading 1 h ago")
    do $$$AssertEquals(r.%Get(167).rh, 80, "last RH")
    set max = 0, it = r.%GetIterator()
    while it.%GetNext(, .x) { set:x.rh>max max = x.rh }
    do $$$AssertEquals(max, 97, "the week's peak")
}

Method TestMalformedFilesFail()
{
    set ok = $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T09:00,65")
    do $$$AssertEquals(..Error("ok.csv", ok), "", "a well-formed file reads")
    set e = ..Error("header.csv", $lb("time,rh", "2025-12-01T08:00,64", "2025-12-01T09:00,65"))
    do $$$AssertTrue(e [ "header", "wrong header: " _ e)
    set e = ..Error("gap.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T09:00,65", "2025-12-01T11:00,66"))
    do $$$AssertTrue((e [ "line 4") && (e [ "hour after"), "a gap: " _ e)
    set e = ..Error("dup.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T08:00,65"))
    do $$$AssertTrue((e [ "line 3") && (e [ "hour after"), "a duplicate: " _ e)
    set e = ..Error("range.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T09:00,101"))
    do $$$AssertTrue((e [ "line 3") && (e [ "0 to 100"), "RH out of range: " _ e)
    set e = ..Error("nan.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T09:00,wet"))
    do $$$AssertTrue((e [ "line 3") && (e [ "number"), "RH not a number: " _ e)
    set e = ..Error("time.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "Monday 9am,65"))
    do $$$AssertTrue((e [ "line 3") && (e [ "time"), "bad time: " _ e)
    set e = ..Error("cols.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T09:00,65,extra"))
    do $$$AssertTrue((e [ "line 3") && (e [ "2 fields"), "extra field: " _ e)
    set e = ..Error("blank.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "", "2025-12-01T09:00,65"))
    do $$$AssertTrue(e [ "line 3", "blank line: " _ e)
    set e = ..Error("short.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64"))
    do $$$AssertTrue(e [ "at least 2", "one reading: " _ e)
    set sc = ##class(HolidayRush.Humidity.Demo).ReadWeek(..Dir _ "missing.csv", .r)
    do $$$AssertStatusNotOK(sc, "a missing file is an error")
}

/// The shipped week replays into one open demo episode (the last), four closed ones and their SCO issues.
Method TestReplayOfTheWeek()
{
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1), "replay")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'"), 168, "168 demo readings")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1"), 5, "five demo episodes in the week")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Episode WHERE IsDemo = 1 AND ClosedAt IS NULL"), 1, "the last is open")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), 1, "one open demo issue")
    set ep = ##class(HolidayRush.Humidity.Episode).OpenFor("LOC-WARE-001", 1)
    do $$$AssertEquals(ep.PeakRH, 86, "peak of the open episode")
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data.Issue i JOIN HolidayRush_Humidity.Episode e ON i.uid = e.IssueId WHERE e.IsDemo = 1 AND e.ClosedAt IS NOT NULL AND i.status = 'closed'")
    do rs.%Next()
    do $$$AssertEquals(rs.%GetData(1), 4, "the four closed episodes have closed issues")
    // The forecast on the demo stream: the last 4 hours are 86, 86, 83, 80.
    set t = ##class(HolidayRush.Humidity.Trend).ForStream("LOC-WARE-001", "demo", ..Scalar("SELECT MAX(ReadAt) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'"), 1)
    do $$$AssertEquals(t.ratePerHour, -2.1, "demo trend rate")
    do $$$AssertEquals(t.crossing.inHours, 7.1, "demo episode would close in 7.1 h")
}

/// Replays do not pile up closed demo issues: a replay deletes the closed ones and closes the open one, so after any
/// number of replays there are the week's 5 issues (1 open) plus the 1 it replaced.
Method TestReplaysDoNotPileUpIssues()
{
    for i = 1:1:3 { do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(1), "replay " _ i) }
    set q = "SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND impactedObjectId = 'LOC-WARE-001'"
    do $$$AssertEquals(..Count(q), 6, "demo issues after three replays")
    do $$$AssertEquals(..Count(q _ " AND status = 'open'"), 1, "one open")
}

/// A malformed file fails the replay before anything is deleted: the demo stream and its open issue stay.
Method TestBadFileKeepsTheDemoStream()
{
    do $$$AssertStatusOK(##class(HolidayRush.Humidity.Demo).SeedEpisode(), "seed")
    set before = ..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'")
    set bad = ..File("bad.csv", $lb("time,relative_humidity_2m", "2025-12-01T08:00,64", "2025-12-01T09:00,999"))
    set sc = ##class(HolidayRush.Humidity.Demo).SeedEpisode(1, bad)
    do $$$AssertStatusNotOK(sc, "replay of a bad file fails")
    do $$$AssertTrue($system.Status.GetErrorText(sc) [ "bad.csv", "the error names the file: " _ $system.Status.GetErrorText(sc))
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM HolidayRush_Humidity.Reading WHERE Source = 'demo'"), before, "demo readings kept")
    do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE source = 'demo' AND status = 'open'"), 1, "the open demo issue kept")
}

ClassMethod Count(pSql As %String) As %Integer
{
    quit +..Scalar(pSql)
}

ClassMethod Scalar(pSql As %String) As %String
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, pSql)
    do rs.%Next()
    quit rs.%GetData(1)
}

}
