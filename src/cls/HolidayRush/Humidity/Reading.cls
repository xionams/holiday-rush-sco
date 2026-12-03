/// One humidity reading. Source "live" (Open-Meteo) and "demo" (seeded episode) are separate streams.
/// ReadAt is UTC. IsLatest and RecentHoursAbove70 feed the humidity cube; Refresh() maintains them.
Class HolidayRush.Humidity.Reading Extends %Persistent
{

Property WarehouseId As %String(COLLATION = "EXACT", MAXLEN = 100);

Property WarehouseName As %String(MAXLEN = 200);

Property ReadAt As %TimeStamp;

Property RH As %Numeric(SCALE = 1);

/// live | demo
Property Source As %String(COLLATION = "EXACT", VALUELIST = ",live,demo");

/// Hours of the day this reading stands for: 1 for the hourly demo readings, 0.25 for Open-Meteo's 15-minute values.
Property Hours As %Numeric(SCALE = 2) [ InitialExpression = 1 ];

/// 1 on the most recent reading of its warehouse (either source).
Property IsLatest As %Boolean [ InitialExpression = 0 ];

/// Hours this reading stands for if RH > 70 and it is within 24 h of the newest reading of its stream, else 0.
Property RecentHoursAbove70 As %Numeric(SCALE = 2) [ InitialExpression = 0 ];

Index ReadingIdx On (WarehouseId, ReadAt, Source) [ Unique ];

/// The cube window, in hours.
Parameter WINDOWHOURS = 24;

/// Recomputes IsLatest and RecentHoursAbove70 for all readings.
ClassMethod Refresh() As %Status
{
    set sc = $$$OK
    try {
        &sql(UPDATE HolidayRush_Humidity.Reading SET IsLatest = 0, RecentHoursAbove70 = 0)
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT WarehouseId, Source, MAX(ReadAt) FROM HolidayRush_Humidity.Reading GROUP BY WarehouseId, Source")
        while rs.%Next() {
            set wh = rs.%GetData(1), src = rs.%GetData(2), newest = rs.%GetData(3)
            set winStart = ..Shift(newest, -..#WINDOWHOURS * 3600)
            &sql(UPDATE HolidayRush_Humidity.Reading SET RecentHoursAbove70 = Hours
                 WHERE WarehouseId = :wh AND Source = :src AND ReadAt > :winStart AND RH > 70)
            if SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Refresh: SQLCODE " _ SQLCODE) quit
        }
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT WarehouseId, MAX(ReadAt) FROM HolidayRush_Humidity.Reading GROUP BY WarehouseId")
        while rs.%Next() {
            set wh = rs.%GetData(1), newest = rs.%GetData(2)
            &sql(UPDATE HolidayRush_Humidity.Reading SET IsLatest = 1 WHERE WarehouseId = :wh AND ReadAt = :newest)
            if SQLCODE < 0 set sc = $$$ERROR($$$GeneralError, "Refresh: SQLCODE " _ SQLCODE) quit
        }
    } catch ex {
        set sc = ex.AsStatus()
    }
    quit sc
}

/// An ODBC UTC timestamp pSeconds later (or earlier, if negative) than pTimestamp.
ClassMethod Shift(pTimestamp As %TimeStamp, pSeconds As %Integer) As %TimeStamp
{
    set h = $zdatetimeh(pTimestamp, 3), s = $piece(h, ",", 2) + pSeconds, d = +h
    set d = d + ((s - (s # 86400)) / 86400), s = s # 86400
    quit $zdatetime(d _ "," _ s, 3)
}

/// The current UTC time as an ODBC timestamp (whole seconds).
ClassMethod NowUtc() As %TimeStamp
{
    quit $zdatetime($ztimestamp, 3, 1, 0)
}

Storage Default
{
<Data name="ReadingDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>WarehouseId</Value>
</Value>
<Value name="3">
<Value>WarehouseName</Value>
</Value>
<Value name="4">
<Value>ReadAt</Value>
</Value>
<Value name="5">
<Value>RH</Value>
</Value>
<Value name="6">
<Value>Source</Value>
</Value>
<Value name="7">
<Value>Hours</Value>
</Value>
<Value name="8">
<Value>IsLatest</Value>
</Value>
<Value name="9">
<Value>RecentHoursAbove70</Value>
</Value>
</Data>
<DataLocation>^HolidayRush.Humidity.ReadingD</DataLocation>
<DefaultData>ReadingDefaultData</DefaultData>
<IdLocation>^HolidayRush.Humidity.ReadingD</IdLocation>
<IndexLocation>^HolidayRush.Humidity.ReadingI</IndexLocation>
<StreamLocation>^HolidayRush.Humidity.ReadingS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
