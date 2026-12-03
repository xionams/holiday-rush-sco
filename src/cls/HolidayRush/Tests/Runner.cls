/// Used by scripts/test.sh: runs every %UnitTest.TestCase class in a class or package.
Class HolidayRush.Tests.Runner
{

/// Prints HR-TESTS-PASSED only if at least one test class matched and every suite passed.
ClassMethod Main(spec As %String) As %Boolean
{
    set ok = 0
    try {
        set ^UnitTestRoot = "/opt/holidayrush/src"
        set n = 0, ok = 1
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name FROM %Dictionary.ClassDefinition WHERE Name = ? OR Name %STARTSWITH ?", spec, spec _ ".")
        while rs.%Next() {
            set cls = rs.%Get("Name")
            if '$classmethod(cls, "%Extends", "%UnitTest.TestCase") continue
            set n = n + 1
            do ##class(%UnitTest.Manager).RunTest(":" _ cls, "/noload/nodelete")
            set id = $order(^UnitTest.Result(""), -1), suite = ""
            for {
                set suite = $order(^UnitTest.Result(id, suite))
                quit:suite=""
                if $listget(^UnitTest.Result(id, suite), 1) '= 1 set ok = 0
            }
        }
        if 'n write "No test classes match ", spec, "!", ! set ok = 0
    } catch ex {
        write "HARNESS ERROR: ", ex.DisplayString(), !
        set ok = 0
    }
    write !, $select(ok: "HR-TESTS-PASSED", 1: "HR-TESTS-FAILED"), !
    quit ok
}

}
