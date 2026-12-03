/// Loads the CrunchCo CSVs into the SCO data model (SC_Data tables), idempotently.
/// Same convention as the SCO Workbench sample-data loader: a CSV file is named after its table
/// (case and separators ignored, plural -> singular), a header is named after its column, and the
/// primary key column uid is read from an ID (or uid) header. Rows whose uid is already present are
/// skipped, so a second Load() adds nothing. Nothing is guessed: a file that matches no table, or a
/// header that matches no column, is logged and its data is not loaded; rows SCO rejects (a required
/// column with no matching header) are counted and logged, and do not fail the install.
Class HolidayRush.Dataset
{

Parameter SCHEMA = "SC_Data";

/// Loads every *.csv in dir, parents before children (the FOREIGN KEY order SCO reports).
ClassMethod Load(dir As %String, verbose As %Boolean = 1) As %Status
{
    set sc = $$$OK
    try {
        do ..Tables(.tables)
        set rs = ##class(%ResultSet).%New("%File:FileSet")
        $$$ThrowOnError(rs.Execute(dir, "*.csv", "Name"))
        while rs.%Next() {
            set file = rs.Get("Name"), table = ..Resolve(file, .tables)
            if table = "" {
                if verbose write "HolidayRush.Dataset: ", ##class(%File).GetFilename(file), " matches no ", ..#SCHEMA, " table; not loaded", !
                continue
            }
            set files(file) = table
        }
        do ..Order(.files, .ordered)
        for i = 1:1:ordered {
            set sc = $$$ADDSC(sc, ..LoadFile(ordered(i), files(ordered(i)), verbose))
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// tables(normalizedName) = real table name, for the base tables of SC_Data.
ClassMethod Tables(Output tables) [ Private ]
{
    kill tables
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = ? AND TABLE_TYPE = 'BASE TABLE'", ..#SCHEMA)
    while rs.%Next() { set tables(..Normalize(rs.%GetData(1))) = rs.%GetData(1) }
}

/// The table a CSV loads into, or "" (no match, or ambiguous).
ClassMethod Resolve(file As %String, ByRef tables) As %String [ Private ]
{
    set wanted = ..Normalize($piece(##class(%File).GetFilename(file), ".", 1, *-1))
    if $data(tables(wanted)) quit tables(wanted)
    set singular = ..Singular(wanted), found = "", count = 0, key = ""
    for {
        set key = $order(tables(key))
        quit:key=""
        if ..Singular(key) = singular set found = tables(key), count = count + 1
    }
    quit $select(count = 1: found, 1: "")  ; ambiguous names resolve to nothing
}

ClassMethod Normalize(name As %String) As %String [ Private ]
{
    quit $zconvert($zstrip($zconvert(name, "L"), "*P"), "L")
}

/// Crude singular of a normalized name: locations -> location, deliveries -> delivery.
ClassMethod Singular(key As %String) As %String [ Private ]
{
    if ($length(key) > 3) && ($extract(key, *-2, *) = "ies") quit $extract(key, 1, *-3) _ "y"
    if $extract(key, *-1, *) = "es" {
        if $listfind($lb("ch", "sh"), $extract(key, *-3, *-2)) || ($extract(key, *-2) ? 1(1"s",1"x",1"z")) quit $extract(key, 1, *-2)
    }
    if ($extract(key, *) = "s") && ($extract(key, *-1, *) '= "ss") quit $extract(key, 1, *-1)
    quit key
}

/// ordered(1..n) = files, each after the files of the tables it references (FOREIGN KEY parents).
ClassMethod Order(ByRef files, Output ordered) [ Private ]
{
    kill ordered
    set ordered = 0
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT DISTINCT TABLE_NAME, REFERENCED_TABLE_NAME FROM INFORMATION_SCHEMA.KEY_COLUMN_USAGE WHERE TABLE_SCHEMA = ? AND REFERENCED_TABLE_SCHEMA = ? AND CONSTRAINT_TYPE = 'FOREIGN KEY'", ..#SCHEMA, ..#SCHEMA)
    while rs.%Next() { set parents(..Normalize(rs.%GetData(1)), ..Normalize(rs.%GetData(2))) = "" }
    set file = ""
    for {
        set file = $order(files(file))
        quit:file=""
        set byTable(..Normalize(files(file))) = file
    }
    // Repeatedly take, in file-name order, the first file whose parents (that are in this set) are loaded.
    while $data(byTable) {
        set picked = ""
        set t = ""
        for {
            set t = $order(byTable(t))
            quit:t=""
            set waiting = 0, p = ""
            for {
                set p = $order(parents(t, p))
                quit:p=""
                if (p '= t) && $data(byTable(p)) set waiting = 1 quit
            }
            if 'waiting set picked = t quit
        }
        // A cycle (SC_Data has none) falls back to name order rather than dropping files.
        if picked = "" set picked = $order(byTable(""))
        set ordered = ordered + 1, ordered(ordered) = byTable(picked)
        kill byTable(picked)
    }
}

ClassMethod LoadFile(file As %String, table As %String, verbose As %Boolean) As %Status [ Private ]
{
    set sc = $$$OK, added = 0, skipped = 0, failed = 0, inTx = 0
    try {
        do ..Columns(table, .writable, .types)
        set stream = ##class(%Stream.FileCharacter).%New()
        $$$ThrowOnError(stream.LinkToFile(file))
        set header = ..ReadRecord(stream)
        // pass 1: the key. UID beats ID, as in Workbench (an export has both; ID is then the row id).
        set keyIndex = 0
        for name = "uid", "id" {
            for i = 1:1:$listlength(header) {
                if (keyIndex = 0) && (..Normalize($listget(header, i)) = name) set keyIndex = i
            }
            quit:keyIndex
        }
        set label = ##class(%File).GetFilename(file)
        if 'keyIndex {
            if verbose write "HolidayRush.Dataset: ", label, " has no ID/uid header; not loaded into ", table, !
            quit
        }
        // pass 2: every other header that names a writable column of the table.
        set cols = $lb("uid"), idx = $lb(keyIndex), unmapped = ""
        for i = 1:1:$listlength(header) {
            continue:i=keyIndex
            set column = $get(writable(..Normalize($listget(header, i))))
            if (column = "") || (column = "uid") || ($listfind(cols, column)) {
                set unmapped = unmapped _ $lb($listget(header, i))
                continue
            }
            set cols = cols _ $lb(column), idx = idx _ $lb(i)
        }
        if verbose && $listlength(unmapped) write "HolidayRush.Dataset: ", label, " -> ", table, ": headers with no column, not loaded: ", $listtostring(unmapped, ", "), !

        set marks = ""
        for i = 1:1:$listlength(cols) { set marks = marks _ $select(i > 1: ",", 1: "") _ "?" }
        set sql = "INSERT INTO " _ ..#SCHEMA _ "." _ table _ " (""" _ $listtostring(cols, """,""") _ """) VALUES (" _ marks _ ")"
        set insert = ##class(%SQL.Statement).%New()
        $$$ThrowOnError(insert.%Prepare(sql))
        set exists = ##class(%SQL.Statement).%New()
        $$$ThrowOnError(exists.%Prepare("SELECT 1 FROM " _ ..#SCHEMA _ "." _ table _ " WHERE uid = ?"))

        tstart
        set inTx = 1
        while 'stream.AtEnd {
            set row = ..ReadRecord(stream)
            continue:row=""
            set uid = $zstrip($listget(row, keyIndex), "<>W")
            if (uid = "") || $data(seen(uid)) { set skipped = skipped + 1 continue }
            set seen(uid) = ""
            set r = exists.%Execute(uid)
            if r.%Next() { set skipped = skipped + 1 continue }
            kill args
            set args = $listlength(cols)
            for c = 1:1:args {
                set args(c) = ..Cell($listget(row, $listget(idx, c)), $get(types($listget(cols, c))))
            }
            set r = insert.%Execute(args...)
            if r.%SQLCODE < 0 {
                // e.g. a required column whose header matched nothing. Reported, never silent, and not fatal:
                // the rest of the install must still complete.
                set failed = failed + 1
                if verbose && (failed = 1) write "HolidayRush.Dataset: ", label, " row ", uid, " NOT LOADED: SQLCODE ", r.%SQLCODE, " ", r.%Message, !
                continue
            }
            set added = added + 1
        }
        tcommit
        set inTx = 0
        if verbose write "HolidayRush.Dataset: ", label, " -> ", ..#SCHEMA, ".", table, ": added ", added, ", already present/blank/duplicate ", skipped, ", rejected by SCO ", failed, !
    } catch ex {
        trollback:inTx
        set sc = ex.AsStatus()
    }
    quit sc
}

/// writable(normalizedColumn) = column name; types(column) = UPPERCASE SQL type.
/// Writable excludes the identity ID and generated/read-only columns, which SCO maintains itself.
ClassMethod Columns(table As %String, Output writable, Output types) [ Private ]
{
    kill writable, types
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COLUMN_NAME, DATA_TYPE, IS_IDENTITY, IS_GENERATED, IS_UPDATABLE, AUTO_INCREMENT FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ?", ..#SCHEMA, table)
    while rs.%Next() {
        set name = rs.%GetData(1), types(name) = $zconvert(rs.%GetData(2), "U")
        if (rs.%GetData(3) = "YES") || (rs.%GetData(4) = "YES") || (rs.%GetData(5) = "NO") || (rs.%GetData(6) = "YES") continue
        set writable(..Normalize(name)) = name
    }
}

/// One cell in the form its column type needs: "" -> NULL, yes/no -> 1/0 for BIT, date -> timestamp.
ClassMethod Cell(value As %String, type As %String) As %String [ Private ]
{
    set value = $zstrip(value, "<>W")
    if value = "" quit ""
    if (type = "BIT") || (type = "BOOLEAN") {
        set word = $zconvert(value, "U")
        if $listfind($lb("1", "Y", "YES", "T", "TRUE"), word) quit 1
        if $listfind($lb("0", "N", "NO", "F", "FALSE"), word) quit 0
    }
    if (type = "TIMESTAMP") && (value ? 4N1"-"2N1"-"2N) quit value _ " 00:00:00"
    quit value
}

/// Reads one CSV record (a quoted field may contain commas and line breaks) as a $list of fields.
ClassMethod ReadRecord(stream As %Stream.FileCharacter) As %List [ Private ]
{
    set line = stream.ReadLine()
    if (line = "") && stream.AtEnd quit ""
    // an odd number of quotes means a quoted field continues on the next line
    while ($length(line, """") - 1) # 2 {
        quit:stream.AtEnd
        set line = line _ $c(10) _ stream.ReadLine()
    }
    set line = $zstrip(line, ">", $c(13))
    set fields = "", pos = 1, len = $length(line)
    for {
        set value = ""
        if $extract(line, pos) = """" {
            set pos = pos + 1
            for {
                set next = $find(line, """", pos)
                if 'next set value = value _ $extract(line, pos, *), pos = len + 1 quit
                set value = value _ $extract(line, pos, next - 2)
                if $extract(line, next) = """" { set value = value _ """", pos = next + 1 continue }
                set pos = next
                quit
            }
            // skip to the delimiter
            set comma = $find(line, ",", pos)
        } else {
            set comma = $find(line, ",", pos)
            set value = $extract(line, pos, $select(comma: comma - 2, 1: len))
        }
        set fields = fields _ $lb(value)
        quit:'comma
        set pos = comma
    }
    quit fields
}

}
