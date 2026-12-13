/// Used by scripts/test.sh: runs the %UnitTest.TestCase classes of a class or package, each once.
Class HolidayRush.Tests.Runner
{

/// Prints HR-TESTS-PASSED only if at least one test class matched, every matched class ran exactly once and every
/// suite, class and method passed. A class spec runs that class only; a package spec runs the package's directory
/// once (one RunTest call), not once per class.
ClassMethod Main(spec As %String) As %Boolean
{
    set ok = 0
    try {
        set ^UnitTestRoot = "/opt/holidayrush/src"
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name FROM %Dictionary.ClassDefinition WHERE Name = ? OR Name %STARTSWITH ?", spec, spec _ ".")
        set n = 0
        while rs.%Next() {
            set cls = rs.%Get("Name")
            if $classmethod(cls, "%Extends", "%UnitTest.TestCase") set n = n + 1, want(cls) = ""
        }
        if 'n write "No test classes match ", spec, "!", ! quit
        // Sources live in cls/<package path>/<Class>.cls under the root (scripts/test.sh copies src/ there).
        if $data(want(spec)) {
            set testspec = "cls/" _ $translate($piece(spec, ".", 1, *-1), ".", "/") _ ":" _ spec
        } else {
            set testspec = "cls/" _ $translate(spec, ".", "/")
        }
        do ##class(%UnitTest.Manager).RunTest(testspec, "/noload/nodelete")
        set id = $order(^UnitTest.Result(""), -1), ok = 1, suite = ""
        for {
            set suite = $order(^UnitTest.Result(id, suite)) quit:suite=""
            if $listget(^UnitTest.Result(id, suite), 1) '= 1 set ok = 0
            set cls = ""
            for {
                set cls = $order(^UnitTest.Result(id, suite, cls)) quit:cls=""
                set ran(cls) = $get(ran(cls)) + 1
                if $listget(^UnitTest.Result(id, suite, cls), 1) '= 1 set ok = 0
            }
        }
        set cls = ""
        for {
            set cls = $order(want(cls)) quit:cls=""
            if $get(ran(cls)) '= 1 write "Test class ", cls, " ran ", +$get(ran(cls)), " times, expected once", ! set ok = 0
        }
        set cls = ""
        for {
            set cls = $order(ran(cls)) quit:cls=""
            if '$data(want(cls)) write "Unexpected test class ran: ", cls, ! set ok = 0
        }
    } catch ex {
        write "HARNESS ERROR: ", ex.DisplayString(), !
        set ok = 0
    }
    write !, $select(ok: "HR-TESTS-PASSED", 1: "HR-TESTS-FAILED"), !
    quit ok
}

}
