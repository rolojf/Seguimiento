module WorkDate exposing (Day(..), fromTimestamp, iso, minute, parse, shift, today)

import Date
import Time



-- Civil dates use Rolo's fixed Mexico City reference, independent of the client.


type Day
    = Day Date.Date


parse : String -> Maybe Day
parse value =
    Date.fromIsoString value
        |> Result.toMaybe
        |> Maybe.andThen
            (\date ->
                if Date.toIsoString date == value then
                    Just (Day date)

                else
                    Nothing
            )


iso : Day -> String
iso (Day date) =
    Date.toIsoString date


shift : Int -> Day -> Day
shift count (Day date) =
    Day (Date.add Date.Days count date)


zone : Time.Zone
zone =
    Time.customZone -360 []


today : Int -> Day
today milliseconds =
    Day (Date.fromPosix zone (Time.millisToPosix milliseconds))


minute : Int -> Int
minute milliseconds =
    let
        instant =
            Time.millisToPosix milliseconds
    in
    Time.toHour zone instant * 60 + Time.toMinute zone instant


fromTimestamp : String -> Maybe { day : Day, minute : Int }
fromTimestamp value =
    -- BoardStore timestamps are ISO UTC; do not reinterpret them in a browser zone.
    Maybe.map3
        (\day hour minutes ->
            let
                utcMinute =
                    hour * 60 + minutes - 360
            in
            { day =
                if utcMinute < 0 then
                    shift -1 day

                else
                    day
            , minute = modBy 1440 utcMinute
            }
        )
        (parse (String.left 10 value))
        (String.slice 11 13 value |> String.toInt)
        (String.slice 14 16 value |> String.toInt)
