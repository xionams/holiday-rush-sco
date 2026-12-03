/// A period of high humidity at a warehouse, from the second consecutive reading above 70 % until a reading
/// below 65 %. At most one open episode per warehouse and source (IsDemo). IssueId is the SCO issue uid.
Class HolidayRush.Humidity.Episode Extends %Persistent
{

Property WarehouseId As %String(COLLATION = "EXACT", MAXLEN = 100);

Property OpenedAt As %TimeStamp;

/// Empty while open.
Property ClosedAt As %TimeStamp;

Property PeakRH As %Numeric(SCALE = 1);

Property IssueId As %String(MAXLEN = 128);

Property IsDemo As %Boolean [ InitialExpression = 0 ];

Index OpenIdx On (WarehouseId, IsDemo);

/// The open episode of this warehouse and stream, or "".
ClassMethod OpenFor(pWarehouseId As %String, pIsDemo As %Boolean) As HolidayRush.Humidity.Episode
{
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM HolidayRush_Humidity.Episode WHERE WarehouseId = ? AND IsDemo = ? AND ClosedAt IS NULL", pWarehouseId, +pIsDemo)
    if rs.%Next() quit ..%OpenId(rs.%GetData(1))
    quit ""
}

Storage Default
{
<Data name="EpisodeDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>WarehouseId</Value>
</Value>
<Value name="3">
<Value>OpenedAt</Value>
</Value>
<Value name="4">
<Value>ClosedAt</Value>
</Value>
<Value name="5">
<Value>PeakRH</Value>
</Value>
<Value name="6">
<Value>IssueId</Value>
</Value>
<Value name="7">
<Value>IsDemo</Value>
</Value>
</Data>
<DataLocation>^HolidayRush.Humidity.EpisodeD</DataLocation>
<DefaultData>EpisodeDefaultData</DefaultData>
<IdLocation>^HolidayRush.Humidity.EpisodeD</IdLocation>
<IndexLocation>^HolidayRush.Humidity.EpisodeI</IndexLocation>
<StreamLocation>^HolidayRush.Humidity.EpisodeS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
