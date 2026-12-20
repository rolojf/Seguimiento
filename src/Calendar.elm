module Calendar exposing
    ( Config, new
    , Scope(..)
    , TodayColumn
    , view
    , withWeekStartsOn
    , with24HourTime
    , withViewDayOfMonth
    , withViewWeekdayHeader
    , withViewMonthHeader
    , withViewDayOfWeekHeader
    , withViewMultiDayEvent
    , weekBounds, calendarMonthBounds
    , toRowAndColumn
    , withViewSlot, withWindowDays, withTodayPendingColumn
    )

{-| A stateless calendar for viewing events or anything else that can be displayed across time.


# Create

@docs Config, new
@docs Scope

@docs view


# Modify the general rendering

@docs withWeekStartsOn
@docs with24HourTime


# Custom viewing

@docs withViewDayOfMonth
@docs withViewWeekdayHeader
@docs withViewMonthHeader
@docs withViewDayOfWeekHeader

@docs withViewMultiDayEvent


# Helpers

@docs weekBounds, calendarMonthBounds
@docs toRowAndColumn

-}

-- Adapted from wolfadex/elm-calendar 1.0.1, commit 15735c5cdd0ebe0ca72c05e39b7a70faa9dd6d5a.
-- Copyright (c) 2024 Wolfgang Schuster. BSD-3-Clause; see public/licenses/elm-calendar.txt.
-- Week uses half-hour cells and a six-day window; Month summarizes activity.

import Date exposing (Date)
import Html exposing (Html)
import Html.Attributes
import Html.Keyed
import Time


{-| Used to describe the "zoom" level of the date data being rendered.
-}
type Scope
    = Week
    | Month


{-| Configuration for rendering a dedicated pending-items hourly column next to today.
-}
type alias TodayColumn msg =
    { today : Date
    , header : Html msg
    , viewHour : Int -> Html msg
    }


{-| An opaque type that holds the configuration for rendering the calendar.
-}
type Config msg
    = Config (InternalConfig msg)


type alias InternalConfig msg =
    { -- Minimally required options
      period : Date
    , scope : Scope

    -- Layout options
    , weekStartsOn : Time.Weekday
    , use24HourTime : Bool
    , windowDays : Int

    -- Custom rendering
    , viewDayOfMonth : Maybe ({ column : Int, row : Int } -> Date -> Html msg)
    , viewWeekdayHeader : Maybe (Int -> Time.Weekday -> Html msg)
    , viewMonthHeader : Maybe (Time.Month -> Html msg)
    , viewDayOfWeekHeader : Maybe (Date -> Html msg)
    , viewSlot : Maybe (Date -> Int -> Html msg)
    , viewMultiDayEvents : Maybe (List ( String, Html msg ))
    , todayColumn : Maybe (TodayColumn msg)
    }


{-| Start building up a new calendar. The `period` tells us
what year, month, and day we are looking at. The `scope` tells
us which "zoom" level to render the data at.

    Calendar.new
        { period = Date.fromCalendarDate 2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.view

-}
new : { period : Date, scope : Scope } -> Config msg
new options =
    Config
        { period = options.period
        , scope = options.scope
        , weekStartsOn = Time.Mon
        , use24HourTime = False
        , windowDays = 3
        , viewDayOfMonth = Nothing
        , viewWeekdayHeader = Nothing
        , viewMonthHeader = Nothing
        , viewDayOfWeekHeader = Nothing
        , viewSlot = Nothing
        , viewMultiDayEvents = Nothing
        , todayColumn = Nothing
        }


{-| By default this the week starts on Monday.
Use this function to change it to another day.

    Calendar.new
        { period = Date.fromCalendarDate 2022 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.withWeekStartsOn Time.Sun
        |> Calendar.view

-}
withWeekStartsOn : Time.Weekday -> Config msg -> Config msg
withWeekStartsOn weekday (Config options) =
    Config
        { options
            | weekStartsOn = weekday
        }


{-| Instead of AM & PM display times in 24-hour format.

    Calendar.new
        { period = Date.fromCalendarDate 2022 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.with24HourTime
        |> Calendar.view

-}
with24HourTime : Config msg -> Config msg
with24HourTime (Config options) =
    Config
        { options
            | use24HourTime = True
        }


{-| Override the default rendering of the day of the month, for the `Month` scope.

    Calendar.new
        { period = Date.fromCalendarDate 2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.withViewDayOfMonth
            (\date ->
                Html.text
                    (String.fromInt (Date.day date))
            )
        |> Calendar.view

-}
withViewDayOfMonth : ({ column : Int, row : Int } -> Date -> Html msg) -> Config msg -> Config msg
withViewDayOfMonth viewDayOfMonth (Config options) =
    Config
        { options
            | viewDayOfMonth = Just viewDayOfMonth
        }


{-| Override the default rendering of the weekday header of the month.

    Calendar.new
        { period = Date.fromCalendarDate 2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.withViewWeekdayHeader
            (\weekday ->
                Html.text <|
                    case weekday of
                        Time.Mon ->
                            "M"

                        Time.Tue ->
                            "T"

                        Time.Wed ->
                            "W"

                        Time.Thu ->
                            "T"

                        Time.Fri ->
                            "F"

                        Time.Sat ->
                            "S"

                        Time.Sun ->
                            "S"
            )
        |> Calendar.view

-}
withViewWeekdayHeader : (Int -> Time.Weekday -> Html msg) -> Config msg -> Config msg
withViewWeekdayHeader viewWeekdayHeader (Config options) =
    Config
        { options
            | viewWeekdayHeader = Just viewWeekdayHeader
        }


{-| Override the default rendering of the month header, for the `Month` scope.

    Calendar.new
        { period = Date.fromCalendarDate  2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.withViewMonthHeader
            (\month ->
                case month of
                    Time.Jan ->
                        Html.text "Jan"

                    Time.Feb ->
                        Html.text "Feb"

                    ...
            )
        |> Calendar.view

-}
withViewMonthHeader : (Time.Month -> Html msg) -> Config msg -> Config msg
withViewMonthHeader viewMonthHeader (Config options) =
    Config
        { options
            | viewMonthHeader = Just viewMonthHeader
        }


{-| Override the default rendering of the day header, for the `Week` scope.

    Calendar.new
        { period = Date.fromCalendarDate 2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.withViewDayOfWeekHeader
            (\date ->
                date
                    |> Date.day
                    |> String.fromInt
                    |> Html.text
            )
        |> Calendar.view

-}
withViewDayOfWeekHeader : (Date -> Html msg) -> Config msg -> Config msg
withViewDayOfWeekHeader viewDayOfWeekHeader (Config options) =
    Config
        { options
            | viewDayOfWeekHeader = Just viewDayOfWeekHeader
        }


{-| Allows for placing things like multi-day events on the calendar,
spaning across multiple grid cells.

    Calendar.new
        { period = Date.fromCalendarDate 2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.withViewMultiDayEvent
            [-- Your custom event rendering here
            ]
        |> Calendar.view

-}
withViewMultiDayEvent : List ( String, Html msg ) -> Config msg -> Config msg
withViewMultiDayEvent viewMultiDayEvents (Config options) =
    Config
        { options
            | viewMultiDayEvents = Just viewMultiDayEvents
        }


{-| Renders your `Config` to `Html`.
If you want to customize the rendering,use one of the various `withView...` functions.

    Calendar.new
        { period = Date.fromCalendarDate 2024 Time.Feb 22
        , scope = Calendar.Month
        }
        |> Calendar.view

-}
view : Config msg -> Html msg
view (Config options) =
    case options.scope of
        Week ->
            viewWeek options

        Month ->
            let
                weeks : Int
                weeks =
                    options
                        |> monthDateRange
                        |> List.length
                        |> (\count -> ceiling (toFloat count / 7))
            in
            Html.div []
                [ case options.viewMonthHeader of
                    Just render ->
                        render (Date.month options.period)

                    Nothing ->
                        Html.h2 [] [ Html.text (monthToLabel (Date.month options.period)) ]
                , Html.Keyed.node "div"
                    [ Html.Attributes.style "display" "grid"
                    , Html.Attributes.style "grid-template-columns" "repeat(7, minmax(0, 1fr))"
                    , Html.Attributes.style "grid-template-rows" ("min-content repeat(" ++ String.fromInt weeks ++ ", 1fr)")
                    , Html.Attributes.style "width" "100%"
                    ]
                    (viewDaysOfWeek options
                        ++ viewMonthDays options
                        ++ Maybe.withDefault [] options.viewMultiDayEvents
                    )
                ]



{-| Render a civil-date half-hour slot (index 0 = 07:00, 31 = 22:30).
-}
withViewSlot : (Date -> Int -> Html msg) -> Config msg -> Config msg
withViewSlot render (Config options) =
    Config { options | viewSlot = Just render }


viewWeek : InternalConfig msg -> Html msg
viewWeek options =
    -- Narrow windows retain the reference date without shrinking columns.
    let
        offsets =
            if options.windowDays == 1 then
                [ 0 ]

            else
                [ 0, 1, 2 ]
    in
    viewTimed options (List.map (\offset -> Date.add Date.Days offset options.period) offsets)


withWindowDays : Int -> Config msg -> Config msg
withWindowDays days (Config options) =
    Config { options | windowDays = days }


{-| Insert an hourly pending-items column immediately to the right of `today` when visible.
-}
withTodayPendingColumn : TodayColumn msg -> Config msg -> Config msg
withTodayPendingColumn col (Config options) =
    Config { options | todayColumn = Just col }


viewTimed : InternalConfig msg -> List Date -> Html msg
viewTimed options dates =
    let
        maybeTodayColumn : Maybe ( Int, TodayColumn msg )
        maybeTodayColumn =
            options.todayColumn
                |> Maybe.andThen
                    (\col ->
                        findIndex ((==) col.today) dates
                            |> Maybe.map (\idx -> ( idx, col ))
                    )

        dayColumn : Int -> Int
        dayColumn dayIdx =
            case maybeTodayColumn of
                Just ( todayIdx, _ ) ->
                    if dayIdx <= todayIdx then
                        dayIdx + 2

                    else
                        dayIdx + 3

                Nothing ->
                    dayIdx + 2

        columnWidths : List String
        columnWidths =
            List.indexedMap
                (\dayIdx _ ->
                    case maybeTodayColumn of
                        Just ( todayIdx, _ ) ->
                            if dayIdx == todayIdx then
                                [ "minmax(0, 1fr)", "minmax(0, 1.05fr)" ]

                            else
                                [ "minmax(0, 1fr)" ]

                        Nothing ->
                            [ "minmax(0, 1fr)" ]
                )
                dates
                |> List.concat

        headers : List (Html msg)
        headers =
            Html.div
                [ Html.Attributes.class "work-time-head"
                , Html.Attributes.style "grid-column" "1"
                , Html.Attributes.style "grid-row" "1"
                ]
                [ Html.text "CDMX" ]
                :: (List.indexedMap
                        (\dayIdx date ->
                            let
                                dayHeaderNode =
                                    Html.div
                                        [ Html.Attributes.class "work-date-head"
                                        , Html.Attributes.style "grid-column" (String.fromInt (dayColumn dayIdx))
                                        , Html.Attributes.style "grid-row" "1"
                                        ]
                                        [ case options.viewDayOfWeekHeader of
                                            Just render ->
                                                render date

                                            Nothing ->
                                                Html.text (Date.toIsoString date)
                                        ]
                            in
                            case maybeTodayColumn of
                                Just ( todayIdx, col ) ->
                                    if dayIdx == todayIdx then
                                        [ dayHeaderNode
                                        , Html.div
                                            [ Html.Attributes.class "work-date-head"
                                            , Html.Attributes.style "grid-column" (String.fromInt (todayIdx + 3))
                                            , Html.Attributes.style "grid-row" "1"
                                            ]
                                            [ col.header ]
                                        ]

                                    else
                                        [ dayHeaderNode ]

                                Nothing ->
                                    [ dayHeaderNode ]
                        )
                        dates
                        |> List.concat
                   )

        todayPendingHours : List (Html msg)
        todayPendingHours =
            case maybeTodayColumn of
                Just ( todayIdx, col ) ->
                    let
                        todayPendingColNumber =
                            todayIdx + 3
                    in
                    List.map
                        (\h ->
                            let
                                ( rowStart, span ) =
                                    if h == 7 then
                                        ( 2, 1 )

                                    else if h == 22 then
                                        ( 31, 1 )

                                    else
                                        ( 3 + (h - 8) * 2, 2 )
                            in
                            Html.div
                                [ Html.Attributes.style "grid-column" (String.fromInt todayPendingColNumber)
                                , Html.Attributes.style "grid-row" (String.fromInt rowStart ++ " / span " ++ String.fromInt span)
                                , Html.Attributes.style "min-width" "0"
                                ]
                                [ col.viewHour h ]
                        )
                        (List.range 7 22)

                Nothing ->
                    []

        slotRows : List (Html msg)
        slotRows =
            List.concatMap
                (\index ->
                    let
                        row =
                            index + 1
                    in
                    Html.div
                        [ Html.Attributes.classList [ ( "work-hour", True ), ( "work-half-hour", modBy 2 index == 1 ) ]
                        , Html.Attributes.style "grid-column" "1"
                        , Html.Attributes.style "grid-row" (String.fromInt row)
                        ]
                        [ Html.text
                            (String.padLeft 2 '0' (String.fromInt (7 + index // 2))
                                ++ (if modBy 2 index == 0 then
                                        ":00"

                                    else
                                        ":30"
                                   )
                            )
                        ]
                        :: List.indexedMap
                            (\dayIdx date ->
                                case options.viewSlot of
                                    Just render ->
                                        render date index

                                    Nothing ->
                                        Html.div
                                            [ Html.Attributes.class "work-slot"
                                            , Html.Attributes.style "grid-column" (String.fromInt (dayColumn dayIdx))
                                            , Html.Attributes.style "grid-row" (String.fromInt row)
                                            ]
                                            []
                            )
                            dates
                )
                (List.range 1 30)
    in
    Html.div [ Html.Attributes.class "work-grid-scroll" ]
        [ Html.div
            [ Html.Attributes.class "work-time-grid"
            , Html.Attributes.style "grid-template-columns" ("3.1rem " ++ String.join " " columnWidths)
            ]
            (headers ++ todayPendingHours ++ slotRows)
        ]


monthToLabel : Time.Month -> String
monthToLabel month =
    case month of
        Time.Jan ->
            "January"

        Time.Feb ->
            "February"

        Time.Mar ->
            "March"

        Time.Apr ->
            "April"

        Time.May ->
            "May"

        Time.Jun ->
            "June"

        Time.Jul ->
            "July"

        Time.Aug ->
            "August"

        Time.Sep ->
            "September"

        Time.Oct ->
            "October"

        Time.Nov ->
            "November"

        Time.Dec ->
            "December"


viewDaysOfWeek : InternalConfig msg -> List ( String, Html msg )
viewDaysOfWeek options =
    options.weekStartsOn
        |> daysOfWeek
        |> List.indexedMap
            (\index weekday ->
                ( weekdayToShortLabel weekday
                , case options.viewWeekdayHeader of
                    Just viewWeekdayHeader ->
                        viewWeekdayHeader index weekday

                    Nothing ->
                        Html.div
                            [ Html.Attributes.style "border" "1px solid black"
                            , Html.Attributes.style "grid-row" "1"
                            , Html.Attributes.style "grid-column" (String.fromInt (index + 1))
                            ]
                            [ Html.text (weekdayToShortLabel weekday) ]
                )
            )


daysOfWeek : Time.Weekday -> List Time.Weekday
daysOfWeek start =
    case start of
        Time.Mon ->
            [ Time.Mon, Time.Tue, Time.Wed, Time.Thu, Time.Fri, Time.Sat, Time.Sun ]

        Time.Tue ->
            [ Time.Tue, Time.Wed, Time.Thu, Time.Fri, Time.Sat, Time.Sun, Time.Mon ]

        Time.Wed ->
            [ Time.Wed, Time.Thu, Time.Fri, Time.Sat, Time.Sun, Time.Mon, Time.Tue ]

        Time.Thu ->
            [ Time.Thu, Time.Fri, Time.Sat, Time.Sun, Time.Mon, Time.Tue, Time.Wed ]

        Time.Fri ->
            [ Time.Fri, Time.Sat, Time.Sun, Time.Mon, Time.Tue, Time.Wed, Time.Thu ]

        Time.Sat ->
            [ Time.Sat, Time.Sun, Time.Mon, Time.Tue, Time.Wed, Time.Thu, Time.Fri ]

        Time.Sun ->
            [ Time.Sun, Time.Mon, Time.Tue, Time.Wed, Time.Thu, Time.Fri, Time.Sat ]


weekdayToShortLabel : Time.Weekday -> String
weekdayToShortLabel weekday =
    case weekday of
        Time.Sun ->
            "Sun"

        Time.Mon ->
            "Mon"

        Time.Tue ->
            "Tue"

        Time.Wed ->
            "Wed"

        Time.Thu ->
            "Thu"

        Time.Fri ->
            "Fri"

        Time.Sat ->
            "Sat"


weekdayToLabel : Time.Weekday -> String
weekdayToLabel weekday =
    case weekday of
        Time.Sun ->
            "Sunday"

        Time.Mon ->
            "Monday"

        Time.Tue ->
            "Tuesday"

        Time.Wed ->
            "Wednesday"

        Time.Thu ->
            "Thursday"

        Time.Fri ->
            "Friday"

        Time.Sat ->
            "Saturday"


viewMonthDays : InternalConfig msg -> List ( String, Html msg )
viewMonthDays options =
    options
        |> monthDateRange
        |> List.indexedMap (viewMonthDay options)


monthDateRange : InternalConfig msg -> List Date
monthDateRange options =
    let
        ( firstDate, lastDate ) =
            calendarMonthBounds options.weekStartsOn options.period
    in
    Date.range Date.Day 1 firstDate (Date.add Date.Days 1 lastDate)


startOfWeek : Time.Weekday -> Date.Interval
startOfWeek weekday =
    case weekday of
        Time.Mon ->
            Date.Monday

        Time.Tue ->
            Date.Tuesday

        Time.Wed ->
            Date.Wednesday

        Time.Thu ->
            Date.Thursday

        Time.Fri ->
            Date.Friday

        Time.Sat ->
            Date.Saturday

        Time.Sun ->
            Date.Sunday


endOfWeek : Time.Weekday -> Date.Interval
endOfWeek weekday =
    case weekday of
        Time.Mon ->
            Date.Sunday

        Time.Tue ->
            Date.Monday

        Time.Wed ->
            Date.Tuesday

        Time.Thu ->
            Date.Wednesday

        Time.Fri ->
            Date.Thursday

        Time.Sat ->
            Date.Friday

        Time.Sun ->
            Date.Saturday


viewMonthDay : InternalConfig msg -> Int -> Date -> ( String, Html msg )
viewMonthDay options index date =
    let
        column =
            modBy 7 index + 1

        row =
            (index // 7) + 2
    in
    ( monthToLabel (Date.month date) ++ "-" ++ String.fromInt (Date.day date)
    , case options.viewDayOfMonth of
        Just viewDayOfMonth ->
            viewDayOfMonth { column = column, row = row } date

        Nothing ->
            Html.div
                [ Html.Attributes.style "min-width" "0"
                , Html.Attributes.style "grid-column" (String.fromInt column)
                , Html.Attributes.style "grid-row" (String.fromInt row)
                ]
                [ Html.div
                    [ Html.Attributes.style "border" "1px solid black"
                    , Html.Attributes.style "width" "100%"
                    , Html.Attributes.style "height" "100%"
                    , Html.Attributes.style "display" "flex"
                    , Html.Attributes.style "justify-content" "center"
                    , Html.Attributes.style "align-items" "center"
                    ]
                    [ Html.text (String.fromInt (Date.day date)) ]
                ]
    )



-- HELPERS


{-| Rounds to the last day of the month of the given date.
-}
ceilingMonth : Date -> Date
ceilingMonth date =
    date
        |> Date.add Date.Months 1
        |> Date.floor Date.Month
        |> Date.add Date.Days -1


{-| Get the first and last day of the week that the given date is in,
relative to the start day of the week.

    import Date
    import Time

    Calendar.weekBounds Time.Sun (Date.fromCalendarDate 2024 Time.Apr 1)
    --> (Date.fromCalendarDate 2024 Time.Mar 31, Date.fromCalendarDate 2024 Time.Apr 6)

-}
weekBounds : Time.Weekday -> Date -> ( Date, Date )
weekBounds weekStartsOn date =
    let
        start =
            date
                |> Date.floor (startOfWeek weekStartsOn)

        end =
            date
                |> Date.ceiling (endOfWeek weekStartsOn)
    in
    ( start, end )


{-| Get the first and last day of the calendar month that the given date is in.
E.g. in April 2024 the 1st is on a Monday and the 30th is on a Tuesday. If the
first day of the week is Sunday then the start date will be 2024-03-31 and the
end date will be 2024-05-04.

    import Date
    import Time

    Calendar.calendarMonthBounds Time.Sun (Date.fromCalendarDate 2024 Time.Apr 1)
    --> ( Date.fromCalendarDate  2024 Time.Mar 31, Date.fromCalendarDate  2024 Time.May 4 )

-}
calendarMonthBounds : Time.Weekday -> Date -> ( Date, Date )
calendarMonthBounds weekStartsOn date =
    let
        start =
            date
                |> Date.floor Date.Month
                |> Date.floor (startOfWeek weekStartsOn)

        end =
            date
                |> ceilingMonth
                |> Date.ceiling (endOfWeek weekStartsOn)
    in
    ( start, end )


{-| Get the row and column of the given date in a calendar month view.
Useful for placing content in the calendar grid.

    import Date
    import Time

    Calendar.toRowAndColumn Time.Sun (Date.fromCalendarDate 2024 Time.Apr 15)
    --> { row = 4, column = 2 }

-}
toRowAndColumn : Time.Weekday -> Date -> { column : Int, row : Int }
toRowAndColumn weekStartsOn date =
    let
        ( start, end ) =
            calendarMonthBounds weekStartsOn date

        index =
            Date.range Date.Day 1 start end
                |> findIndex ((==) date)
                |> Maybe.withDefault 0

        column =
            modBy 7 index + 1

        row =
            (index // 7) + 2
    in
    { column = column, row = row }


findIndex : (a -> Bool) -> List a -> Maybe Int
findIndex =
    findIndexHelp 0


findIndexHelp : Int -> (a -> Bool) -> List a -> Maybe Int
findIndexHelp index predicate list =
    case list of
        [] ->
            Nothing

        x :: xs ->
            if predicate x then
                Just index

            else
                findIndexHelp (index + 1) predicate xs
