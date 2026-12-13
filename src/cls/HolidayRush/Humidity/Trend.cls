/// Humidity trend forecast: "at the current rate, RH crosses the alert line in N hours".
/// The fit (Fit) is IRIS Embedded Python, standard library only: a least-squares line through the readings of the
/// last WINDOWHOURS hours. With no episode open and RH rising, the crossing is the episode threshold
/// (Rule.OPENABOVE, 70); with an episode open and RH falling, it is the closing threshold (Rule.CLOSEBELOW, 65).
/// /morning shows it per warehouse ("trend"); the screen prints it under the reading.
Class HolidayRush.Humidity.Trend
{

/// Readings within this many hours of the newest one are fitted.
Parameter WINDOWHOURS = 3;

/// A crossing further ahead than this is not reported: a 3-hour trend says nothing about tomorrow.
Parameter HORIZONHOURS = 24;

/// The fitted points must span at least this many hours.
Parameter MINSPANHOURS = 0.5;

/// The forecast for one stream of one warehouse, from the readings up to pLatest: a %DynamicObject
/// {ratePerHour, points, windowHours, crossing: {threshold, direction ("above"|"below"), inHours} or null},
/// or "" if there is too little data or anything fails (the morning summary must not fail on a forecast).
ClassMethod ForStream(pWarehouseId As %String, pSource As %String, pLatest As %TimeStamp, pEpisodeOpen As %Boolean) As %DynamicObject
{
    try {
        set from = ##class(HolidayRush.Humidity.Reading).Shift(pLatest, -..#WINDOWHOURS * 3600)
        set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ReadAt, RH FROM HolidayRush_Humidity.Reading " _
            "WHERE WarehouseId = ? AND Source = ? AND ReadAt >= ? AND ReadAt <= ? ORDER BY ReadAt", pWarehouseId, pSource, from, pLatest)
        set points = []
        while rs.%Next() { do points.%Push({"at": (rs.%GetData(1)), "rh": (+rs.%GetData(2))}) }
        set out = ..Forecast(points.%ToJSON(), pEpisodeOpen)
    } catch {
        set out = ""
    }
    quit out
}

/// Whether a stream can give a forecast at pLatest: at least two readings within WINDOWHOURS up to pLatest, spanning
/// at least MINSPANHOURS (the rule Fit applies). /morning shows the live stream only once this holds.
ClassMethod HasEnoughData(pWarehouseId As %String, pSource As %String, pLatest As %TimeStamp) As %Boolean
{
    set from = ##class(HolidayRush.Humidity.Reading).Shift(pLatest, -..#WINDOWHOURS * 3600)
    set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*), MIN(ReadAt), MAX(ReadAt) FROM HolidayRush_Humidity.Reading " _
        "WHERE WarehouseId = ? AND Source = ? AND ReadAt >= ? AND ReadAt <= ?", pWarehouseId, pSource, from, pLatest)
    if 'rs.%Next() || (rs.%GetData(1) < 2) quit 0
    set a = $zdatetimeh(rs.%GetData(2), 3), b = $zdatetimeh(rs.%GetData(3), 3)
    set span = (($piece(b, ",") - $piece(a, ",")) * 86400) + ($piece(b, ",", 2) - $piece(a, ",", 2))
    quit span >= (..#MINSPANHOURS * 3600)
}

/// Forecast from a JSON array of {at: ODBC or ISO timestamp, rh}: see ForStream. Never throws.
ClassMethod Forecast(pPoints As %String, pEpisodeOpen As %Boolean = 0) As %DynamicObject
{
    try {
        set json = ..Fit(pPoints, ##class(HolidayRush.Humidity.Rule).#OPENABOVE, ##class(HolidayRush.Humidity.Rule).#CLOSEBELOW,
            ''pEpisodeOpen, ..#WINDOWHOURS, ..#HORIZONHOURS, ..#MINSPANHOURS)
        set out = $select(json = "": "", 1: {}.%FromJSON(json))
    } catch {
        set out = ""
    }
    quit out
}

/// The least-squares fit, in Embedded Python. Returns the forecast as JSON, or "" when fewer than two readings
/// fall in the window or they span less than minSpan hours. Raises ValueError on input it cannot read.
ClassMethod Fit(pointsJson As %String, openAbove As %Numeric, closeBelow As %Numeric, episodeOpen As %Integer, windowHours As %Numeric, horizonHours As %Numeric, minSpan As %Numeric) As %String [ Language = python ]
{
    import json
    from datetime import datetime

    def parse(ts):
        # ODBC "2026-12-01 12:00:00[.fff]" or ISO "2026-12-01T12:00:00[Z]"
        return datetime.fromisoformat(str(ts).replace("Z", "").replace("T", " ").split(".")[0])

    def num(v):
        # whole numbers as int, so the JSON says 3 and not 3.0
        v = float(v)
        return int(v) if v.is_integer() else v

    raw = json.loads(pointsJson)
    points = sorted((parse(p["at"]), float(p["rh"])) for p in raw)
    if len(points) < 2:
        return ""
    newest = points[-1][0]
    window = [(t, rh) for t, rh in points if (newest - t).total_seconds() <= float(windowHours) * 3600]
    xs = [(t - newest).total_seconds() / 3600 for t, _ in window]
    ys = [rh for _, rh in window]
    if len(window) < 2 or (max(xs) - min(xs)) < float(minSpan):
        return ""
    mx, my = sum(xs) / len(xs), sum(ys) / len(ys)
    slope = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / sum((x - mx) ** 2 for x in xs)
    rate = round(slope, 1) + 0.0   # + 0.0 turns -0.0 into 0.0
    latest = ys[-1]
    crossing = None
    if rate > 0 and not int(episodeOpen) and latest <= float(openAbove):
        crossing = {"threshold": float(openAbove), "direction": "above", "inHours": (float(openAbove) - latest) / slope}
    elif rate < 0 and int(episodeOpen) and latest >= float(closeBelow):
        crossing = {"threshold": float(closeBelow), "direction": "below", "inHours": (latest - float(closeBelow)) / -slope}
    if crossing is not None:
        if crossing["inHours"] > float(horizonHours):
            crossing = None
        else:
            crossing["threshold"] = num(crossing["threshold"])
            crossing["inHours"] = num(round(crossing["inHours"], 1))
    return json.dumps({"ratePerHour": num(rate), "points": len(window), "windowHours": num(windowHours), "crossing": crossing})
}

}
