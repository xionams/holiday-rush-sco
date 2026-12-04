/// Loads the CrunchCo CSVs into the SCO data model (SC_Data tables), idempotently.
/// Same convention as the SCO Workbench sample-data loader: a CSV file is named after its table
/// (case and separators ignored, plural -> singular), a header is named after its column, and the
/// primary key column uid is read from an ID (or uid) header. Rows whose uid is already present are
/// skipped, so a second Load() adds nothing. Nothing is guessed: a header must have an entry in the Map
/// below or the same name as a column. A file that matches no table (or more than one), a header that is
/// accounted for by neither, any row SCO rejects and any blank/duplicate uid make Load() return an error:
/// no silent partial dataset.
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
        set unmatched = ""
        while rs.%Next() {
            set file = rs.Get("Name"), table = ..Resolve(file, .tables)
            if table = "" {
                set unmatched = unmatched _ $select(unmatched = "": "", 1: ", ") _ ##class(%File).GetFilename(file)
                continue
            }
            set files(file) = table
        }
        // Checked before anything is loaded, so an unexpected file leaves the tables untouched.
        if unmatched '= "" {
            set sc = $$$ERROR($$$GeneralError, "HolidayRush.Dataset: no single " _ ..#SCHEMA _ " table matches " _ unmatched _ "; nothing loaded")
            quit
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
    set sc = $$$OK, added = 0, skipped = 0, failed = 0, lost = 0, inTx = 0
    try {
        do ..Columns(table, .writable, .types)
        set stream = ##class(%Stream.FileCharacter).%New()
        $$$ThrowOnError(stream.LinkToFile(file))
        set header = ..ReadRecord(stream)
        set label = ##class(%File).GetFilename(file)
        // Resolve every header: explicit Map entry, else identical column name (case/separators ignored).
        // A header that is neither mapped, identical, nor listed as dropped is an error, never a silent skip.
        do ..LoadMap(.map)
        set cols = "", idx = "", keyIndex = 0, unresolved = "", dropped = ""
        for i = 1:1:$listlength(header) {
            set h = $listget(header, i), entry = $get(map($zconvert(label, "L"), $zconvert(h, "L")))
            if entry = "" {
                set norm = ..Normalize(h)
                set entry = $get(writable(norm))
                if (entry = "") && ((norm = "uid") || (norm = "id")) set entry = "uid"
            }
            if entry = "" { set unresolved = unresolved _ $lb(h) continue }
            if entry = "-" { set dropped = dropped _ $lb(h) continue }
            // UID beats ID when a file has both (an export carries the row id in ID)
            if (entry = "uid") {
                if (keyIndex '= 0) && (..Normalize($listget(header, keyIndex)) = "uid") continue
                set keyIndex = i
                continue
            }
            if '$data(writable(..Normalize(entry))) || $listfind(cols, entry) {
                set unresolved = unresolved _ $lb(h _ "->" _ entry) continue
            }
            set cols = cols _ $lb(entry), idx = idx _ $lb(i)
        }
        if unresolved '= "" $$$ThrowStatus($$$ERROR($$$GeneralError, label _ ": headers with no column mapping: " _ $listtostring(unresolved, ", ")))
        if 'keyIndex $$$ThrowStatus($$$ERROR($$$GeneralError, label _ ": no key header (ID, uid or a Map entry to uid)"))
        set cols = $lb("uid") _ cols, idx = $lb(keyIndex) _ idx
        // Location: also split Coordinates "lat, lon" into latitude and longitude (coordinates kept as given)
        set coordAt = $listfind(cols, "coordinates"), derived = 0
        if (table = "Location") && coordAt {
            set cols = cols _ $lb("latitude", "longitude"), derived = 1
        }
        if verbose && $listlength(dropped) write "HolidayRush.Dataset: ", label, " -> ", table, ": dropped by design: ", $listtostring(dropped, ", "), !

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
            if (uid = "") || $data(seen(uid)) { set lost = lost + 1 continue }
            set seen(uid) = ""
            set r = exists.%Execute(uid)
            if r.%Next() { set skipped = skipped + 1 continue }
            kill args
            set args = $listlength(cols)
            for c = 1:1:$listlength(idx) {
                set args(c) = ..Cell($listget(row, $listget(idx, c)), $get(types($listget(cols, c))))
            }
            if derived {
                set coords = $listget(row, $listget(idx, coordAt))
                set args($listlength(idx) + 1) = $zstrip($piece(coords, ",", 1), "<>W"), args($listlength(idx) + 2) = $zstrip($piece(coords, ",", 2), "<>W")
            }
            set r = insert.%Execute(args...)
            if r.%SQLCODE < 0 {
                set failed = failed + 1
                if verbose && (failed = 1) write "HolidayRush.Dataset: ", label, " row ", uid, " REJECTED: SQLCODE ", r.%SQLCODE, " ", r.%Message, !
                continue
            }
            set added = added + 1
        }
        tcommit
        set inTx = 0
        // never a silent partial dataset: every CSV row must be in the table
        if failed || lost set sc = $$$ERROR($$$GeneralError, label _ ": " _ failed _ " rows rejected by SCO, " _ lost _ " rows with blank or duplicate uid; the dataset is incomplete")
        if verbose write "HolidayRush.Dataset: ", label, " -> ", ..#SCHEMA, ".", table, ": added ", added, ", already present/blank/duplicate ", skipped, ", rejected by SCO ", failed, ", blank/duplicate uid ", lost, !
    } catch ex {
        trollback:inTx
        set sc = ex.AsStatus()
    }
    quit sc
}

/// map(lowercase file, lowercase header) = column, or "-" for a header dropped on purpose.
ClassMethod LoadMap(Output map) [ Private ]
{
    kill map
    set stream = ##class(%Dictionary.CompiledXData).%OpenId($classname() _ "||Map").Data
    while 'stream.AtEnd {
        set line = $zstrip(stream.ReadLine(), "<>W")
        if (line = "") || ($extract(line) = "#") || ($extract(line) = "<") continue
        set map($zconvert($zstrip($piece(line, "|", 1), "<>W"), "L"), $zconvert($zstrip($piece(line, "|", 2), "<>W"), "L")) = $zstrip($piece(line, "|", 3), "<>W")
    }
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


/// CSV header -> SC_Data column, one line per header whose name differs from its column:
///   file.csv | Header | column            (column "uid" = the primary key)
///   file.csv | Header | -  | reason       (dropped on purpose; SC_Data has nowhere to put it)
/// Headers that equal a column name (ignoring case and separators) need no line. Documented in docs/data-model.md.
XData Map [ MimeType = text/plain ]
{
BOM.csv | bomid | uid
customers.csv | PrimaryLocation | primaryLocationId
suppliers.csv | PrimaryLocation | primaryLocationId
demandPlan.csv | Product | productId
demandPlan.csv | Location | locationId
demandPlan.csv | PeriodLength | timeFrameDays
inventoryThresholds.csv | LocationId | siteLocationId
inventoryThresholds.csv | UpperThreshold | quantityUpperThreshold
inventoryThresholds.csv | LowerThreshold | quantityLowerThreshold
locations.csv | State | stateProvince
locations.csv | Zip | postalCode
productInventory.csv | LocationId | siteLocationId
productInventory.csv | UoM | quantityUom
products.csv | Brand | productBrand
products.csv | Category | productCategory
products.csv | Family | productFamily
products.csv | ImageUrl | - | SC_Data.Product has no image column (and the CSV values are currency codes)
purchaseOrders.csv | Status | orderStatus
purchaseOrders.csv | PlacedDate | orderPlacedDate
purchaseOrders.csv | ShipTo | shipToLocationId
purchaseOrders.csv | ValueCurrency | orderCurrency
purchaseOrders.csv | RequestShipDate | requestedShipDate
salesOrders.csv | Status | orderStatus
salesOrders.csv | Type | - | SC_Data.SalesOrder has no type column
salesOrders.csv | PlacedDate | orderPlacedDate
salesOrders.csv | ShipTo | shipToLocationId
salesOrders.csv | ValueCurrency | orderCurrency
salesOrders.csv | RequestShipDate | requestedShipDate
purchaseOrderLines.csv | OrderId | purchaseOrderId
purchaseOrderLines.csv | UoM | unitOfMeasure
purchaseOrderLines.csv | Currency | valueCurrency
salesOrderLines.csv | OrderId | salesOrderId
salesOrderLines.csv | UoM | unitOfMeasure
salesOrderLines.csv | Currency | valueCurrency
supplyShipments.csv | OriginId | originLocationId
supplyShipments.csv | DestinationId | destinationLocationId
supplyShipments.csv | ShipDate | actualShipDate
supplyShipments.csv | ETA | estimatedTimeOfArrival
supplyShipments.csv | DeliveryDate | actualTimeOfArrival
supplyShipments.csv | RequestedDeliveryDate | requestedTimeOfArrival
supplyShipments.csv | CommittedDeliveryDate | committedTimeOfArrival
salesShipments.csv | OriginId | originLocationId
salesShipments.csv | DestinationId | destinationLocationId
salesShipments.csv | ShipDate | actualShipDate
salesShipments.csv | ETA | estimatedTimeOfArrival
salesShipments.csv | DeliveryDate | actualTimeOfArrival
salesShipments.csv | RequestedDeliveryDate | requestedTimeOfArrival
salesShipments.csv | CommittedDeliveryDate | committedTimeOfArrival
supplyShipmentLines.csv | ShipmentId | supplyShipmentId
supplyShipmentLines.csv | OrderLineId | purchaseOrderLineId
supplyShipmentLines.csv | OrderId | purchaseOrderId
supplyShipmentLines.csv | OrderLineNumber | purchaseOrderLineNumber
supplyShipmentLines.csv | Quantity | quantityShipped
supplyShipmentLines.csv | UoM | unitOfMeasure
salesShipmentLines.csv | ShipmentId | salesShipmentId
salesShipmentLines.csv | OrderLineId | salesOrderLineId
salesShipmentLines.csv | OrderId | salesOrderId
salesShipmentLines.csv | OrderLineNumber | salesOrderLineNumber
salesShipmentLines.csv | Quantity | quantityShipped
salesShipmentLines.csv | UoM | unitOfMeasure
}
}
