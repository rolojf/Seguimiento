module Backup exposing (decode, encode, migrateLegacy)

import Activity
import ActivityCodec
import BoardStore
import Dict exposing (Dict)
import Domain exposing (..)
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Set exposing (Set)
import WorkCodec
import WorkDate
import WorkPlan


formatName : String
formatName =
    "seguimiento-lamdera-backup"


formatVersion : Int
formatVersion =
    11


singleOwnerVersion : Int
singleOwnerVersion =
    3


previousVersion : Int
previousVersion =
    2


legacyFormat : String
legacyFormat =
    "seguimiento-d1-backup"


legacyVersion : Int
legacyVersion =
    1


templateVersion : Int
templateVersion =
    1


snapshotVersion : Int
snapshotVersion =
    1


type RowFormat
    = LegacyRows
    | CurrentRows
    | MultiOwnerRows
    | BoxRows
    | WorkRows
    | ActivityRows
    | TemplateRows


decode : String -> Result String ( Board, Archive )
decode source =
    D.decodeString backupDecoder source |> Result.mapError decodeError


-- Explicit conversion of an old export, never part of decode or app startup.
migrateLegacy : String -> Result String String
migrateLegacy source =
    D.decodeString (D.map2 Tuple.pair (D.field "formatVersion" D.int) (D.field "exportedAt" timestampDecoder)) source
        |> Result.mapError decodeError
        |> Result.andThen
            (\( version, exportedAt ) ->
                if version >= formatVersion then
                    Err "Este archivo ya usa el modelo de actividades. No se eliminará nada."

                else
                    decode source
                        |> Result.map
                            (\( board, archive ) ->
                                let
                                    migrated =
                                        { board
                                            | activities = Dict.empty
                                            , activity = { requirements = [], workOrder = [], dailySlots = Dict.empty }
                                        }
                                in
                                encode exportedAt migrated archive
                            )
            )


backupDecoder : Decoder ( Board, Archive )
backupDecoder =
    D.map2 Tuple.pair (D.field "format" D.string) (D.field "formatVersion" D.int)
        |> D.andThen
            (\( format, version ) ->
                if format == formatName && (version == formatVersion || version == 10 || version == 9) then
                    readBackup unifiedTables

                else if format == formatName && version == 8 then
                    currentBackup TemplateRows (boxPendingRows TemplateRows)

                else if format == formatName && version == 7 then
                    currentBackup ActivityRows (boxPendingRows ActivityRows)

                else if format == formatName && version == 6 then
                    currentBackup WorkRows (boxPendingRows WorkRows)

                else if format == formatName && version == 5 then
                    currentBackup BoxRows (boxPendingRows BoxRows)

                else if format == formatName && version == 4 then
                    currentBackup MultiOwnerRows (rows (pendingDecoder MultiOwnerRows pendingContent) |> verified validPendingOrder)

                else if format == formatName && version == singleOwnerVersion then
                    currentBackup CurrentRows (rows (pendingDecoder CurrentRows pendingContent) |> verified validPendingOrder)

                else if format == formatName && version == previousVersion then
                    currentBackup LegacyRows
                        (rows (pendingDecoder LegacyRows previousContent)
                            |> verified validPreviousOrder
                            |> D.map reindexPending
                        )

                else if format == legacyFormat && version == legacyVersion then
                    legacyBackup

                else
                    D.fail "Formato o versión de respaldo no compatible."
            )


legacyBackup : Decoder ( Board, Archive )
legacyBackup =
    strict [ "format", "formatVersion", "exportedAt", "tables" ]
        []
        (D.map2 (\_ tables -> tables)
            (D.field "exportedAt" timestampDecoder)
            (D.field "tables" (tablesDecoder LegacyRows (rows legacyPending |> D.map reindexPending)))
        )


currentBackup : RowFormat -> Decoder (Dict String Pending) -> Decoder ( Board, Archive )
currentBackup rowFormat pendingRows =
    readBackup (tablesDecoder rowFormat pendingRows)


readBackup : Decoder ( Board, Archive ) -> Decoder ( Board, Archive )
readBackup tables =
    strict [ "format", "formatVersion", "exportedAt", "nextId", "tables" ]
        []
        (D.map3 (\_ nextId decoded -> ( nextId, decoded ))
            (D.field "exportedAt" timestampDecoder)
            (D.field "nextId" positiveInt)
            (D.field "tables" tables)
            |> D.andThen
                (\( nextId, ( board, archive ) ) ->
                    if nextId >= board.nextId then
                        D.succeed ( { board | nextId = nextId }, archive )

                    else
                        D.fail "nextId debe superar los identificadores elm- existentes."
                )
        )


unifiedTables : Decoder ( Board, Archive )
unifiedTables =
    strict
        [ "checks", "opportunities", "activities", "processes", "process_templates", "process_snapshots", "agenda", "activity", "revision", "pending_order_revision", "reviews" ]
        []
        (D.map8
            (\checks opportunities activities processes templates snapshots schedule activity ->
                ( { opportunities = opportunities
                  , activities = activities
                  , processes = processes
                  , processTemplates = templates
                  , nextId = nextSequence (Set.fromList (Dict.keys opportunities ++ Dict.keys activities ++ Dict.keys processes ++ Dict.keys templates))
                  , revision = 0
                  , pendingOrderRevision = 0
                  , schedule = schedule
                  , activity = activity
                  }
                , Archive checks snapshots
                )
            )
            (D.field "checks" (archiveRows checkDecoder))
            (D.field "opportunities" (rows (opportunityDecoder TemplateRows)))
            (D.field "activities" (rows activityRow))
            (D.field "processes" (rows (processDecoder TemplateRows)))
            (D.field "process_templates" (rows processTemplateDecoder))
            (D.field "process_snapshots" (archiveRows snapshotDecoder))
            (D.field "agenda" WorkCodec.agendaDecoder)
            (D.field "activity" ActivityCodec.decoder)
            |> restoreMeta
            |> verified
                (\( board, _ ) ->
                    validPendingOrder (pendings board)
                        |> Result.andThen (\_ -> validateLinks board)
                        |> Result.andThen (\_ -> validateWork board)
                        |> Result.andThen (\_ -> Activity.validate board)
                        |> Result.andThen (\_ -> Activity.validateAgenda board)
                )
        )


restoreMeta : Decoder ( Board, Archive ) -> Decoder ( Board, Archive )
restoreMeta decoder =
    D.map4
        (\( board, archive ) revision orderRevision restore ->
            restore { board | revision = revision, pendingOrderRevision = orderRevision }
                |> Result.map (\updated -> ( updated, archive ))
        )
        decoder
        (D.field "revision" nonnegativeInt)
        (D.field "pending_order_revision" nonnegativeInt)
        (D.field "reviews" (reviewsDecoder TemplateRows))
        |> D.andThen fromResult


activityRow : Decoder Actividad
activityRow =
    strict
        [ "id", "title", "owner", "modality", "status", "deleted", "version", "created_at", "updated_at", "position", "origin", "location" ]
        []
        (D.map2 (\withRow applyMeta -> applyMeta withRow)
            (D.map6 Actividad
                (D.field "id" identifier)
                (D.field "title" D.string)
                (D.field "owner" ownerDecoder)
                (D.field "modality" ActivityCodec.modalityDecoder)
                (D.field "status" pendingStatus)
                (D.field "deleted" sqliteBool)
            )
            (D.map6 (\version created updated position origin location make -> make version created updated position origin location)
                (D.field "version" positiveInt)
                (D.field "created_at" timestampDecoder)
                (D.field "updated_at" timestampDecoder)
                (D.field "position" nonnegativeInt)
                (D.field "origin" originDecoder)
                (D.field "location" locationDecoder)
            )
            |> verified validActivity
        )


validActivity : Actividad -> Result String ()
validActivity item =
    case asPending item of
        Just row ->
            if item.modalidad == Separador && item.status /= Approved then
                Err "Un separador no puede tener estado de aprobación o cumplimiento."

            else
                BoardStore.validatePending row.fields

        Nothing ->
            if item.owner /= Rolando || not (List.member item.status [ Approved, AwaitingApproval UserOne, CompletedBy UserOne Reviewed, CompletedBy UserTwo (NeedsReview UserOne) ]) then
                Err "El estado de un trabajo o cita no es válido."

            else
                Ok ()


tablesDecoder : RowFormat -> Decoder (Dict String Pending) -> Decoder ( Board, Archive )
tablesDecoder rowFormat pendingRows =
    strict
        ([ "checks", "opportunities", "pending", "processes", "process_snapshots" ]
            ++ (if hasWork rowFormat then
                    [ "work_plan", "pending_links" ]

                else
                    []
               )
            ++ (if hasActivity rowFormat then
                    [ "activity", "revision", "pending_order_revision", "reviews" ]

                else
                    []
               )
            ++ (if rowFormat == TemplateRows then
                    [ "process_templates" ]

                else
                    []
               )
        )
        []
        (D.map8
            (\checks opportunities pending processes templates snapshots workPlan pendingLinks ->
                let
                    ids =
                        Set.fromList (Dict.keys opportunities ++ Dict.keys pending ++ Dict.keys processes ++ Dict.keys templates)
                in
                ( { empty
                        | opportunities = opportunities
                        , processes = processes
                        , processTemplates = templates
                        , nextId = nextSequence ids
                        , activity = { requirements = [], workOrder = Dict.keys workPlan.works, dailySlots = Dict.empty }
                    }
                  , Archive checks snapshots
                  , ( pending, pendingLinks, workPlan )
                  )
            )
            (D.field "checks" (archiveRows checkDecoder))
            (D.field "opportunities" (rows (opportunityDecoder rowFormat)))
            (D.field "pending" pendingRows)
            (D.field "processes" (rows (processDecoder rowFormat)))
            (if rowFormat == TemplateRows then
                D.field "process_templates" (rows processTemplateDecoder)

             else
                D.succeed defaultTemplates
            )
            (D.field "process_snapshots" (archiveRows snapshotDecoder))
            (if hasWork rowFormat then
                D.field "work_plan" WorkCodec.modelDecoder

             else
                D.succeed WorkPlan.empty
            )
            (if hasWork rowFormat then
                D.field "pending_links" (D.dict WorkCodec.linkDecoder)

             else
                D.succeed Dict.empty
            )
            |> D.andThen
                (\( board, archive, ( pending, links, plan ) ) ->
                    fromLegacy board pending links plan
                        |> Result.map (\updated -> ( updated, archive ))
                        |> fromResult
                )
            |> withBoardState rowFormat
            |> verified
                (\( board, _ ) ->
                    if hasLinks rowFormat then
                        validateLinks board
                            |> Result.andThen (\_ -> validateWork board)
                            |> Result.andThen (\_ -> Activity.validate board)
                            |> Result.andThen (\_ -> Activity.validateAgenda board)

                    else
                        Ok ()
                )
        )


fromResult : Result String a -> Decoder a
fromResult value =
    case value of
        Ok decoded ->
            D.succeed decoded

        Err error ->
            D.fail error


-- Historical backups split the two modalities into separate tables.
fromLegacy : Board -> Dict String Pending -> Dict String WorkPlan.Link -> WorkPlan.Model -> Result String Board
fromLegacy board pending links plan =
    let
        validLink id link =
            case Dict.get id pending of
                Nothing ->
                    False

                Just item ->
                    pendingCompletion item.fields.content /= Nothing
                        && (case item.origin of
                                ProcessTask processId _ ->
                                    link == WorkPlan.ProcessLink processId

                                Standalone ->
                                    True
                           )

        addPending id item acc =
            let
                saved =
                    putPending item acc
            in
            case ( item.origin, Dict.get id links ) of
                ( Standalone, Just link ) ->
                    { saved | activities = Dict.update id (Maybe.map (\entry -> { entry | modalidad = Simple (Just link) })) saved.activities }

                _ ->
                    saved
    in
    if List.any (\id -> Dict.member id plan.works) (Dict.keys pending) then
        Err "El respaldo repite un identificador de actividad."

    else if not (List.all (\( id, link ) -> validLink id link) (Dict.toList links)) then
        Err "El respaldo contiene relaciones de pendientes no válidas."

    else
        Ok (setAgenda defaultTemplateTime plan (Dict.foldl addPending board pending))


restoreLegacy : ActivityCodec.LegacyState -> Board -> Result String Board
restoreLegacy state board =
    if List.any (\id -> Dict.get id board.activities |> Maybe.andThen asWork |> (==) Nothing) (Dict.keys state.workOrigins) then
        Err "El respaldo indica un origen para un trabajo inexistente."

    else
        Ok
            { board
                | activity = { requirements = state.requirements, workOrder = state.workOrder, dailySlots = Dict.empty }
                , activities =
                    Dict.map
                        (\id item -> { item | origin = Dict.get id state.workOrigins |> Maybe.withDefault item.origin })
                        board.activities
            }




hasWork : RowFormat -> Bool
hasWork format =
    format == WorkRows || format == ActivityRows || format == TemplateRows


hasActivity : RowFormat -> Bool
hasActivity format =
    format == ActivityRows || format == TemplateRows



-- V7 adds collaboration metadata separately from the shared work-plan codec.
-- V8 simplifies reviews to opportunities only while remaining backward compatible with v7.


withBoardState : RowFormat -> Decoder ( Board, Archive ) -> Decoder ( Board, Archive )
withBoardState format decoder =
    if not (hasActivity format) then
        decoder

    else
        D.map5
            (\( board, archive ) activity revision orderRevision restore ->
                restoreLegacy activity { board | revision = revision, pendingOrderRevision = orderRevision }
                    |> Result.andThen restore
                    |> Result.map (\restored -> ( restored, archive ))
            )
            decoder
            (D.field "activity" ActivityCodec.legacyDecoder)
            (D.field "revision" nonnegativeInt)
            (D.field "pending_order_revision" nonnegativeInt)
            (D.field "reviews" (reviewsDecoder format))
            |> D.andThen (Result.map D.succeed >> Result.withDefault (D.fail "Los avisos de revisión no corresponden al tablero."))


reviewValue : Review -> E.Value
reviewValue review =
    case review of
        Reviewed ->
            E.null

        NeedsReview user ->
            E.string (userName user)


reviewDecoder : Decoder Review
reviewDecoder =
    D.oneOf [ D.null Reviewed, D.map NeedsReview userDecoder ]


encodeReviews : Board -> E.Value
encodeReviews board =
    E.object
        [ ( "opportunities", E.dict identity (\item -> reviewValue item.review) board.opportunities )
        ]


reviewsDecoder : RowFormat -> Decoder (Board -> Result String Board)
reviewsDecoder format =
    let
        applyOppReviews opportunities board =
            if Dict.keys opportunities == Dict.keys board.opportunities then
                Ok
                    { board
                        | opportunities =
                            Dict.map (\id item -> { item | review = Dict.get id opportunities |> Maybe.withDefault Reviewed }) board.opportunities
                    }

            else
                Err "Revisiones incompletas."
    in
    if format == TemplateRows then
        strict [ "opportunities" ]
            []
            (D.field "opportunities" (D.dict reviewDecoder) |> D.map applyOppReviews)

    else
        strict [ "opportunities", "processes" ]
            []
            (D.map2 (\opportunities _ -> applyOppReviews opportunities)
                (D.field "opportunities" (D.dict reviewDecoder))
                (D.field "processes" (D.dict (D.dict (D.map2 Tuple.pair (D.field "applicability" reviewDecoder) (D.field "completions" (D.list reviewDecoder))))))
            )


hasLinks : RowFormat -> Bool
hasLinks format =
    format == MultiOwnerRows || format == BoxRows || hasWork format


locationFields : RowFormat -> List String
locationFields format =
    if format == BoxRows || hasWork format then
        [ "location" ]

    else
        []


withLocation : RowFormat -> Decoder { a | location : Location } -> Decoder { a | location : Location }
withLocation format decoder =
    if format == BoxRows || hasWork format then
        D.map2 (\item location -> { item | location = location }) decoder (D.field "location" locationDecoder)

    else
        decoder


locationDecoder : Decoder Location
locationDecoder =
    D.string
        |> D.andThen
            (\value ->
                case value of
                    "board" ->
                        D.succeed OnBoard

                    "box" ->
                        D.succeed InBox

                    _ ->
                        D.fail "La ubicación debe ser board o box."
            )


encodeLocation : Location -> E.Value
encodeLocation location =
    E.string
        (if location == InBox then
            "box"

         else
            "board"
        )


opportunityDecoder : RowFormat -> Decoder Opportunity
opportunityDecoder format =
    let
        extra =
            case format of
                LegacyRows ->
                    []

                _ ->
                    [ "status", "completionSuggested" ]
    in
    strict
        [ "id", "title", "category", "kind", "x", "y", "z", "dx", "dy", "notes", "source", "proposed", "version", "deleted", "created_at", "updated_at" ]
        (extra ++ locationFields format)
        (D.map8
            (\id fields dx dy status version createdAt updatedAt ->
                Opportunity id fields dx dy status version createdAt updatedAt Reviewed OnBoard
            )
            (D.field "id" identifier)
            opportunityFields
            (D.field "dx" offsetDecoder)
            (D.field "dy" offsetDecoder)
            (opportunityState format)
            (D.field "version" positiveInt)
            (D.field "created_at" timestampDecoder)
            (D.field "updated_at" timestampDecoder)
            |> withLocation format
        )


opportunityState : RowFormat -> Decoder OpportunityStatus
opportunityState format =
    let
        legacy =
            D.field "deleted" sqliteBool
                |> D.map
                    (\deleted ->
                        if deleted then
                            DiscardedOpportunity

                        else
                            ActiveOpportunity NoCompletionProposal
                    )
    in
    case format of
        LegacyRows ->
            legacy

        _ ->
            -- Older version 3 rows infer their state from deleted and have no proposal.
            D.map3
                (\old explicit suggested ->
                    let
                        status =
                            Maybe.withDefault old explicit
                    in
                    if (status == DiscardedOpportunity) /= (old == DiscardedOpportunity) then
                        D.fail "El estado de la oportunidad contradice deleted."

                    else if Maybe.withDefault False suggested then
                        case status of
                            ActiveOpportunity _ ->
                                D.succeed (ActiveOpportunity CompletionProposed)

                            _ ->
                                D.fail "Solo una oportunidad activa puede tener una propuesta de cumplimiento."

                    else
                        D.succeed status
                )
                legacy
                (optional "status" oppStatusDecoder)
                (optional "completionSuggested" D.bool)
                |> D.andThen identity


oppStatusDecoder : Decoder OpportunityStatus
oppStatusDecoder =
    D.string
        |> D.andThen
            (\status ->
                case status of
                    "active" ->
                        D.succeed (ActiveOpportunity NoCompletionProposal)

                    "discarded" ->
                        D.succeed DiscardedOpportunity

                    "completed" ->
                        D.succeed CompletedOpportunity

                    _ ->
                        D.fail "Estado de oportunidad no reconocido."
            )


opportunityFields : Decoder OpportunityFields
opportunityFields =
    D.succeed OpportunityFields
        |> using (D.field "title" D.string)
        |> using (D.field "category" categoryDecoder)
        |> using (D.field "kind" kindDecoder)
        |> using (D.field "x" ratingDecoder)
        |> using (D.field "y" ratingDecoder)
        |> using (D.field "z" ratingDecoder)
        |> using (D.field "notes" D.string)
        |> using (D.field "source" D.string)
        |> using (D.field "proposed" sqliteBool)
        |> verified BoardStore.validateOpportunity


legacyPending : Decoder Pending
legacyPending =
    strict [ "id", "title", "owner", "done", "version", "deleted", "created_at", "updated_at" ]
        []
        (D.map6
            (\id fields deleted version createdAt updatedAt ->
                Pending id fields deleted version createdAt updatedAt 0 Standalone OnBoard
            )
            (D.field "id" identifier)
            (D.map3 (\title owner status -> PendingFields (PendingTask title status) owner)
                (D.field "title" D.string)
                (D.field "owner" ownerDecoder)
                (D.field "done" oldPendingStatus)
                |> verified BoardStore.validatePending
            )
            (D.field "deleted" sqliteBool)
            (D.field "version" positiveInt)
            (D.field "created_at" timestampDecoder)
            (D.field "updated_at" timestampDecoder)
        )


pendingDecoder : RowFormat -> Decoder PendingContent -> Decoder Pending
pendingDecoder format contentDecoder =
    strict
        ([ "id", "content", "owner", "position", "version", "deleted", "created_at", "updated_at" ]
            ++ (if hasLinks format then
                    [ "origin" ]

                else
                    []
               )
        )
        (locationFields format)
        (D.map8 (\id fields deleted version createdAt updatedAt position origin -> Pending id fields deleted version createdAt updatedAt position origin OnBoard)
            (D.field "id" identifier)
            (D.map2 PendingFields
                (D.field "content" contentDecoder)
                (D.field "owner" ownerDecoder)
                |> verified BoardStore.validatePending
            )
            (D.field "deleted" sqliteBool)
            (D.field "version" positiveInt)
            (D.field "created_at" timestampDecoder)
            (D.field "updated_at" timestampDecoder)
            (D.field "position" nonnegativeInt)
            (if hasLinks format then
                D.field "origin" originDecoder

             else
                D.succeed Standalone
            )
            |> withLocation format
        )


originDecoder : Decoder PendingOrigin
originDecoder =
    D.field "type" D.string
        |> D.andThen
            (\kind ->
                case kind of
                    "standalone" ->
                        strict [ "type" ] [] (D.succeed Standalone)

                    "processTask" ->
                        strict [ "type", "processId", "taskId" ]
                            []
                            (D.map2 ProcessTask
                                (D.field "processId" identifier)
                                (D.field "taskId" identifier)
                            )

                    _ ->
                        D.fail "Origen de pendiente no reconocido."
            )


pendingContent : Decoder PendingContent
pendingContent =
    contentWith "status" pendingStatus


previousContent : Decoder PendingContent
previousContent =
    contentWith "done" oldPendingStatus


contentWith : String -> Decoder PendingStatus -> Decoder PendingContent
contentWith statusField statusDecoder =
    D.field "type" D.string
        |> D.andThen
            (\kind ->
                case kind of
                    "task" ->
                        strict [ "type", "title", statusField ]
                            []
                            (D.map2 PendingTask
                                (D.field "title" D.string)
                                (D.field statusField statusDecoder)
                            )

                    "separator" ->
                        strict [ "type", "text" ]
                            []
                            (D.map Separator (D.field "text" D.string))

                    _ ->
                        D.fail "Tipo de fila de pendientes no reconocido."
            )


oldPendingStatus : Decoder PendingStatus
oldPendingStatus =
    D.map
        (\done ->
            if done then
                LegacyCompleted

            else
                Approved
        )
        sqliteBool


pendingStatus : Decoder PendingStatus
pendingStatus =
    D.field "type" D.string
        |> D.andThen
            (\status ->
                case status of
                    "awaitingApproval" ->
                        strict [ "type", "user" ]
                            []
                            (D.map AwaitingApproval (D.field "user" userDecoder))

                    "approved" ->
                        strict [ "type" ] [] (D.succeed Approved)

                    "completed" ->
                        strict [ "type", "by", "review" ]
                            []
                            (D.map2 Tuple.pair
                                (D.field "by" userDecoder)
                                (D.field "review" D.string)
                                |> D.andThen (\( by, review ) -> completedStatus by review)
                            )

                    "legacyCompleted" ->
                        strict [ "type" ] [] (D.succeed LegacyCompleted)

                    _ ->
                        D.fail "Estado de pendiente no reconocido."
            )


completedStatus : User -> String -> Decoder PendingStatus
completedStatus by review =
    case review of
        "reviewed" ->
            D.succeed (CompletedBy by Reviewed)

        "pending" ->
            -- The completer cannot also be the user asked to confirm completion.
            D.succeed
                (CompletedBy by
                    (NeedsReview
                        (case by of
                            UserOne ->
                                UserTwo

                            UserTwo ->
                                UserOne
                        )
                    )
                )

        _ ->
            D.fail "La revisión de cumplimiento debe ser reviewed o pending."


userDecoder : Decoder User
userDecoder =
    D.string
        |> D.andThen
            (\name ->
                case name of
                    "Rolo" ->
                        D.succeed UserOne

                    "Dot" ->
                        D.succeed UserTwo

                    _ ->
                        D.fail "El usuario debe ser Rolo o Dot."
            )



-- Keep the old relative order while completed rows leave the active list.
-- D1 positions start at zero, so its original created_at/id order is retained.


reindexPending : Dict String Pending -> Dict String Pending
reindexPending items =
    List.foldl
        (\owner result ->
            orderedPending owner (Dict.foldl (\_ item -> putPending item) empty result)
                |> List.indexedMap (\position item -> { item | position = position })
                |> List.foldl (\item indexed -> Dict.insert item.id item indexed) result
        )
        items
        [ Rolando, Dot, Others ]



-- Older Box exports did not reserve completed slots. Validate their original
-- active order before reindexing; current reserved-slot exports stay unchanged.


boxPendingRows : RowFormat -> Decoder (Dict String Pending)
boxPendingRows format =
    rows (pendingDecoder format pendingContent)
        |> D.andThen
            (\items ->
                case validPendingOrder items of
                    Ok () ->
                        D.succeed items

                    Err error ->
                        case validOldBoxOrder items of
                            Ok () ->
                                D.succeed (reindexPending items)

                            Err _ ->
                                D.fail error
            )


validOldBoxOrder : Dict String Pending -> Result String ()
validOldBoxOrder items =
    validateOrder
        (\owner ->
            Dict.values items
                |> List.filter (\item -> not item.deleted && not (pendingIsComplete item.fields.content) && item.fields.owner == owner)
                |> List.sortBy .position
        )


validPendingOrder : Dict String Pending -> Result String ()
validPendingOrder items =
    validateOrder (\owner -> orderedPending owner (Dict.foldl (\_ item -> putPending item) empty items))


validPreviousOrder : Dict String Pending -> Result String ()
validPreviousOrder items =
    -- Version 2 positions included completed tasks among the active rows.
    validateOrder
        (\owner ->
            Dict.values items
                |> List.filter (\item -> not item.deleted && item.fields.owner == owner)
                |> List.sortBy .position
        )


validateOrder : (Owner -> List Pending) -> Result String ()
validateOrder ordered =
    let
        valid owner =
            let
                positions =
                    ordered owner |> List.map .position
            in
            positions == List.range 0 (List.length positions - 1)
    in
    if List.all valid [ Rolando, Dot, Others ] then
        Ok ()

    else
        Err "Las posiciones activas de cada responsable deben ser consecutivas, desde 0 y sin duplicados."


processTemplateDecoder : Decoder ProcessTemplate
processTemplateDecoder =
    strict [ "id", "name", "tasks", "version", "created_at", "updated_at" ]
        []
        (D.map6 ProcessTemplate
            (D.field "id" identifier)
            (D.field "name" D.string)
            (D.field "tasks" (D.list templateTaskDecoder))
            (D.field "version" positiveInt)
            (D.field "created_at" timestampDecoder)
            (D.field "updated_at" timestampDecoder)
            |> verified (\template -> BoardStore.validateTemplate { name = template.name, tasks = template.tasks })
        )


templateTaskDecoder : Decoder TemplateTask
templateTaskDecoder =
    strict [ "id", "title", "owner", "requires" ]
        []
        (D.map4 TemplateTask
            (D.field "id" identifier)
            (D.field "title" D.string)
            (D.field "owner" ownerDecoder)
            (D.field "requires" (D.list identifier))
        )


processDecoder : RowFormat -> Decoder Process
processDecoder format =
    if format == TemplateRows then
        strict [ "id", "client", "template_id", "template_name", "start_date", "context", "status", "version", "created_at", "updated_at" ]
            []
            (D.map7 Process
                (D.field "id" identifier)
                (D.map4 ProcessFields
                    (D.field "client" D.string)
                    (D.field "template_id" identifier)
                    (D.field "start_date" D.string)
                    (D.field "context" D.string)
                    |> verified BoardStore.validateProcess
                )
                (D.field "template_name" identifier)
                (D.field "status" processStatus)
                (D.field "version" positiveInt)
                (D.field "created_at" timestampDecoder)
                (D.field "updated_at" timestampDecoder)
            )

    else
        legacyProcessDecoder format


legacyProcessDecoder : RowFormat -> Decoder Process
legacyProcessDecoder format =
    let
        ( extra, statusDecoder ) =
            case format of
                LegacyRows ->
                    ( [], D.succeed ActiveProcess )

                CurrentRows ->
                    -- Earlier version 3 exports did not include a process status.
                    ( [ "status" ], optional "status" processStatus |> D.map (Maybe.withDefault ActiveProcess) )

                _ ->
                    ( [ "status" ], D.field "status" processStatus )
    in
    strict
        [ "id", "client", "type", "start_date", "context", "template_version", "states", "closed_override", "closed_reason", "legacy_summary", "version", "created_at", "updated_at" ]
        extra
        (D.field "type" legacyProcessKind
            |> D.andThen
                (\( templateId, templateName ) ->
                    D.map8
                        (\id fields status _ _ _ version ( createdAt, updatedAt ) ->
                            Process id fields templateName status version createdAt updatedAt
                        )
                        (D.field "id" identifier)
                        (D.map4 ProcessFields
                            (D.field "client" D.string)
                            (D.succeed templateId)
                            (D.field "start_date" D.string)
                            (D.field "context" D.string)
                            |> verified BoardStore.validateProcess
                        )
                        statusDecoder
                        (D.field "states" (jsonString (D.dict D.value)))
                        (D.map2 Tuple.pair (D.field "closed_override" sqliteBool) (D.field "closed_reason" D.string))
                        (D.map2 Tuple.pair (D.field "legacy_summary" D.string) (D.field "template_version" (exactInt templateVersion)))
                        (D.field "version" positiveInt)
                        (D.map2 Tuple.pair (D.field "created_at" timestampDecoder) (D.field "updated_at" timestampDecoder))
                )
        )


legacyProcessKind : Decoder ( String, String )
legacyProcessKind =
    D.string
        |> D.andThen
            (\value ->
                case value of
                    "nueva_oti" ->
                        D.succeed ( newOtiTemplateId, "Nueva OTI" )

                    "entregas" ->
                        D.succeed ( deliveriesTemplateId, "Entregas" )

                    _ ->
                        D.fail "Tipo de proceso no reconocido."
            )


processStatus : Decoder ProcessStatus
processStatus =
    D.string
        |> D.andThen
            (\status ->
                case status of
                    "active" ->
                        D.succeed ActiveProcess

                    "completed" ->
                        D.succeed CompletedProcess

                    _ ->
                        D.fail "Estado de proceso no reconocido."
            )


validateLinks : Board -> Result String ()
validateLinks board =
    Dict.values (pendings board)
        |> List.foldl
            (\item result ->
                result
                    |> Result.andThen
                        (\seen ->
                            case item.origin of
                                Standalone ->
                                    Ok seen

                                ProcessTask processId taskId ->
                                    let
                                        key =
                                            ( processId, taskId, item.fields.owner )
                                    in
                                    if List.member key seen then
                                        Err "Hay pendientes con el mismo vínculo de proceso, tarea y responsable."

                                    else
                                        validateLink board item processId
                                            |> Result.map (\_ -> key :: seen)
                        )
            )
            (Ok [])
        |> Result.map (\_ -> ())


validateLink : Board -> Pending -> String -> Result String ()
validateLink board item processId =
    case item.fields.content of
        Separator _ ->
            Err "Un separador no puede estar vinculado a un proceso."

        PendingTask _ _ ->
            case Dict.get processId board.processes of
                Nothing ->
                    Err "El proceso vinculado al pendiente no existe."

                Just process ->
                    if item.deleted then
                        Ok ()

                    else if not (pendingIsComplete item.fields.content) && process.status == CompletedProcess then
                        Err "Un proceso completado no puede tener pendientes vinculados abiertos."

                    else
                        Ok ()


checkDecoder : Decoder { id : String }
checkDecoder =
    strict [ "id", "done", "updated_at" ]
        []
        (D.map3 (\id _ _ -> { id = id })
            (D.field "id" identifier)
            (D.field "done" sqliteBool)
            (D.field "updated_at" timestampDecoder)
        )


snapshotDecoder : Decoder { id : String }
snapshotDecoder =
    strict [ "id", "schema_version", "payload", "created_at" ]
        []
        (D.map4 (\id _ _ _ -> { id = id })
            (D.field "id" identifier)
            (D.field "schema_version" (exactInt snapshotVersion))
            (D.field "payload" (jsonString snapshotPayload))
            (D.field "created_at" timestampDecoder)
        )


snapshotPayload : Decoder ()
snapshotPayload =
    strict
        [ "migrationId", "sourceSiteVersion", "sourceCommit", "createdAt", "oldDefaults", "effectiveChecks", "checks", "opportunities", "pending" ]
        []
        (D.succeed (\_ _ _ _ _ _ _ _ _ -> ())
            |> using (D.field "migrationId" identifier)
            |> using (D.field "sourceSiteVersion" positiveInt)
            |> using (D.field "sourceCommit" identifier)
            |> using (D.field "createdAt" timestampDecoder)
            |> using (D.field "oldDefaults" checkMap)
            |> using (D.field "effectiveChecks" checkMap)
            |> using (D.field "checks" (rows checkDecoder))
            |> using (D.field "opportunities" (rows (opportunityDecoder LegacyRows)))
            |> using (D.field "pending" (rows legacyPending))
        )


checkMap : Decoder (Dict String Bool)
checkMap =
    D.dict D.bool
        |> verified
            (\checks ->
                if List.any (String.trim >> String.isEmpty) (Dict.keys checks) then
                    Err "Las casillas históricas necesitan identificadores no vacíos."

                else
                    Ok ()
            )



-- Validate historical rows, then retain their original JSON values rather than discard fields.


archiveRows : Decoder { a | id : String } -> Decoder String
archiveRows decoder =
    D.map2 (\_ value -> E.encode 0 value) (rows decoder) D.value


rows : Decoder { a | id : String } -> Decoder (Dict String { a | id : String })
rows decoder =
    D.list decoder
        |> D.andThen
            (\items ->
                let
                    indexed =
                        Dict.fromList (List.map (\item -> ( item.id, item )) items)
                in
                if Dict.size indexed == List.length items then
                    D.succeed indexed

                else
                    D.fail "La tabla contiene identificadores duplicados."
            )


strict : List String -> List String -> Decoder a -> Decoder a
strict required allowed decoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\pairs ->
                let
                    keys =
                        List.map Tuple.first pairs

                    missing =
                        List.filter (\key -> not (List.member key keys)) required

                    extra =
                        List.filter (\key -> not (List.member key (required ++ allowed))) keys
                in
                if List.isEmpty missing && List.isEmpty extra then
                    decoder

                else
                    D.fail ("Campos del respaldo incompatibles. Faltan: " ++ String.join ", " missing ++ ". No reconocidos: " ++ String.join ", " extra)
            )


optional : String -> Decoder a -> Decoder (Maybe a)
optional name decoder =
    D.keyValuePairs D.value
        |> D.andThen
            (\pairs ->
                if List.any (Tuple.first >> (==) name) pairs then
                    D.field name (D.map Just decoder)

                else
                    D.succeed Nothing
            )


using : Decoder a -> Decoder (a -> b) -> Decoder b
using argument function =
    D.map2 (\fn value -> fn value) function argument


verified : (a -> Result String ()) -> Decoder a -> Decoder a
verified validate decoder =
    decoder
        |> D.andThen
            (\value ->
                case validate value of
                    Ok () ->
                        D.succeed value

                    Err message ->
                        D.fail message
            )


jsonString : Decoder a -> Decoder a
jsonString decoder =
    D.string
        |> D.andThen
            (\source ->
                case D.decodeString decoder source of
                    Ok value ->
                        D.succeed value

                    Err error ->
                        D.fail (decodeError error)
            )


identifier : Decoder String
identifier =
    D.string
        |> verified
            (\value ->
                if String.isEmpty (String.trim value) then
                    Err "El identificador está vacío."

                else
                    Ok ()
            )


timestampDecoder : Decoder String
timestampDecoder =
    D.string
        |> verified
            (\value ->
                if BoardStore.validTimestamp value then
                    Ok ()

                else
                    Err "Se esperaba una fecha UTC válida con formato AAAA-MM-DDTHH:mm:ss.sssZ."
            )


positiveInt : Decoder Int
positiveInt =
    D.int
        |> verified
            (\value ->
                if value > 0 then
                    Ok ()

                else
                    Err "Se esperaba un entero positivo."
            )


nonnegativeInt : Decoder Int
nonnegativeInt =
    D.int
        |> verified
            (\value ->
                if value >= 0 then
                    Ok ()

                else
                    Err "La posición debe ser un entero no negativo."
            )


exactInt : Int -> Decoder Int
exactInt expected =
    D.int
        |> verified
            (\value ->
                if value == expected then
                    Ok ()

                else
                    Err "Versión de formato o plantilla no compatible."
            )


sqliteBool : Decoder Bool
sqliteBool =
    D.int
        |> D.andThen
            (\value ->
                case value of
                    0 ->
                        D.succeed False

                    1 ->
                        D.succeed True

                    _ ->
                        D.fail "Se esperaba un booleano SQLite: 0 o 1."
            )


offsetDecoder : Decoder Float
offsetDecoder =
    D.string
        |> D.andThen
            (\value ->
                case String.toFloat value of
                    Just offset ->
                        if BoardStore.validOffset offset then
                            D.succeed offset

                        else
                            D.fail "Desplazamiento fuera del intervalo -0.32 a 0.32."

                    Nothing ->
                        D.fail "El desplazamiento debe ser un número guardado como texto."
            )


ratingDecoder : Decoder Rating
ratingDecoder =
    D.int
        |> D.andThen
            (\value ->
                case value of
                    1 ->
                        D.succeed One

                    2 ->
                        D.succeed Two

                    3 ->
                        D.succeed Three

                    4 ->
                        D.succeed Four

                    5 ->
                        D.succeed Five

                    _ ->
                        D.fail "Las valoraciones deben estar entre 1 y 5."
            )


categoryDecoder : Decoder Category
categoryDecoder =
    D.string
        |> D.andThen
            (\value ->
                case value of
                    "Ventex" ->
                        D.succeed Ventex

                    "Contratista" ->
                        D.succeed Contractor

                    "Personal" ->
                        D.succeed Personal

                    _ ->
                        D.fail "Categoría no reconocida."
            )


kindDecoder : Decoder Kind
kindDecoder =
    D.string
        |> D.andThen
            (\value ->
                case value of
                    "opportunity" ->
                        D.succeed OpportunityKind

                    "responsibility" ->
                        D.succeed Responsibility

                    _ ->
                        D.fail "Tipo de oportunidad no reconocido."
            )


ownerDecoder : Decoder Owner
ownerDecoder =
    D.string
        |> D.andThen
            (\value ->
                case value of
                    "Rolando" ->
                        D.succeed Rolando

                    "Rolo" ->
                        D.succeed Rolando

                    "dot" ->
                        D.succeed Dot

                    "Dot" ->
                        D.succeed Dot

                    "Otros" ->
                        D.succeed Others

                    _ ->
                        D.fail "Responsable de pendiente no reconocido."
            )


nextSequence : Set String -> Int
nextSequence ids =
    ids
        |> Set.toList
        |> List.filterMap sequenceNumber
        |> List.maximum
        |> Maybe.withDefault 0
        |> (+) 1


sequenceNumber : String -> Maybe Int
sequenceNumber id =
    if String.startsWith "elm-" id then
        String.dropLeft 4 id
            |> String.toInt
            |> Maybe.andThen
                (\number ->
                    if number > 0 && id == "elm-" ++ String.fromInt number then
                        Just number

                    else
                        Nothing
                )

    else
        Nothing



-- Describe the failing path without echoing private record values in errors.


decodeError : D.Error -> String
decodeError error =
    case error of
        D.Field name inner ->
            name ++ ": " ++ decodeError inner

        D.Index index inner ->
            "fila " ++ String.fromInt (index + 1) ++ ": " ++ decodeError inner

        D.OneOf errors ->
            String.join "; " (List.map decodeError errors)

        D.Failure message _ ->
            message



-- Archive strings come only from the validated decoder or Domain.emptyArchive.
-- Keeping these fragments preserves the historical payload strings verbatim.


encode : String -> Board -> Archive -> String
encode exportedAt board archive =
    "{\"format\":"
        ++ E.encode 0 (E.string formatName)
        ++ ",\"formatVersion\":"
        ++ String.fromInt formatVersion
        ++ ",\"exportedAt\":"
        ++ E.encode 0 (E.string exportedAt)
        ++ ",\"nextId\":"
        ++ String.fromInt board.nextId
        ++ ",\"tables\":{\"checks\":"
        ++ archive.checks
        ++ ",\"opportunities\":"
        ++ E.encode 0 (E.list encodeOpportunity (Dict.values board.opportunities))
        ++ ",\"activities\":"
        ++ E.encode 0 (E.list encodeActivity (Dict.values board.activities))
        ++ ",\"processes\":"
        ++ E.encode 0 (E.list encodeProcess (Dict.values board.processes))
        ++ ",\"process_templates\":"
        ++ E.encode 0 (E.list encodeTemplate (Dict.values board.processTemplates))
        ++ ",\"agenda\":"
        ++ E.encode 0 (WorkCodec.agenda board.schedule)
        ++ ",\"activity\":"
        ++ E.encode 0 (ActivityCodec.encode board.activity)
        ++ ",\"revision\":"
        ++ String.fromInt board.revision
        ++ ",\"pending_order_revision\":"
        ++ String.fromInt board.pendingOrderRevision
        ++ ",\"reviews\":"
        ++ E.encode 0 (encodeReviews board)
        ++ ",\"process_snapshots\":"
        ++ archive.snapshots
        ++ "}}"


encodeOpportunity : Opportunity -> E.Value
encodeOpportunity item =
    E.object
        ([ ( "id", E.string item.id )
         , ( "title", E.string item.fields.title )
         , ( "category", E.string (categoryLabel item.fields.category) )
         , ( "kind"
           , E.string
                (if item.fields.kind == OpportunityKind then
                    "opportunity"

                 else
                    "responsibility"
                )
           )
         , ( "location", encodeLocation item.location )
         , ( "x", E.int (rating item.fields.x) )
         , ( "y", E.int (rating item.fields.y) )
         , ( "z", E.int (rating item.fields.z) )
         , ( "dx", E.string (String.fromFloat item.dx) )
         , ( "dy", E.string (String.fromFloat item.dy) )
         , ( "notes", E.string item.fields.notes )
         , ( "source", E.string item.fields.source )
         , ( "proposed", encodeBool item.fields.proposed )
         , ( "deleted", encodeBool (opportunityDiscarded item) )
         , ( "status", E.string (oppStatusName item.status) )
         , ( "completionSuggested", E.bool (completionSuggested item) )
         ]
            ++ encodeMeta item
        )


oppStatusName : OpportunityStatus -> String
oppStatusName status =
    case status of
        ActiveOpportunity _ ->
            "active"

        DiscardedOpportunity ->
            "discarded"

        CompletedOpportunity ->
            "completed"


encodeActivity : Actividad -> E.Value
encodeActivity item =
    E.object
        ([ ( "id", E.string item.id )
         , ( "location", encodeLocation item.location )
         , ( "title", E.string item.title )
         , ( "modality", ActivityCodec.modality item.modalidad )
         , ( "status", encodePendingStatus item.status )
         , ( "owner", E.string (ownerLabel item.owner) )
         , ( "origin", encodeOrigin item.origin )
         , ( "position", E.int item.position )
         , ( "deleted", encodeBool item.deleted )
         ]
            ++ encodeMeta item
        )


encodeOrigin : PendingOrigin -> E.Value
encodeOrigin origin =
    case origin of
        Standalone ->
            E.object [ ( "type", E.string "standalone" ) ]

        ProcessTask processId taskId ->
            E.object
                [ ( "type", E.string "processTask" )
                , ( "processId", E.string processId )
                , ( "taskId", E.string taskId )
                ]




encodePendingStatus : PendingStatus -> E.Value
encodePendingStatus status =
    case status of
        AwaitingApproval reviewer ->
            E.object
                [ ( "type", E.string "awaitingApproval" )
                , ( "user", E.string (userName reviewer) )
                ]

        Approved ->
            E.object [ ( "type", E.string "approved" ) ]

        CompletedBy by review ->
            E.object
                [ ( "type", E.string "completed" )
                , ( "by", E.string (userName by) )
                , ( "review"
                  , E.string
                        (case review of
                            Reviewed ->
                                "reviewed"

                            NeedsReview _ ->
                                "pending"
                        )
                  )
                ]

        LegacyCompleted ->
            E.object [ ( "type", E.string "legacyCompleted" ) ]


encodeProcess : Process -> E.Value
encodeProcess item =
    E.object
        ([ ( "id", E.string item.id )
         , ( "client", E.string item.fields.client )
         , ( "template_id", E.string item.fields.templateId )
         , ( "template_name", E.string item.templateName )
         , ( "start_date", E.string item.fields.startDate )
         , ( "context", E.string item.fields.context )
         , ( "status", E.string (processStatusName item.status) )
         ]
            ++ encodeMeta item
        )


encodeTemplate : ProcessTemplate -> E.Value
encodeTemplate item =
    E.object
        ([ ( "id", E.string item.id )
         , ( "name", E.string item.name )
         , ( "tasks", E.list encodeTemplateTask item.tasks )
         ]
            ++ encodeMeta item
        )


encodeTemplateTask : TemplateTask -> E.Value
encodeTemplateTask task =
    E.object
        [ ( "id", E.string task.id )
        , ( "title", E.string task.title )
        , ( "owner", E.string (ownerLabel task.owner) )
        , ( "requires", E.list E.string task.requires )
        ]


processStatusName : ProcessStatus -> String
processStatusName status =
    case status of
        ActiveProcess ->
            "active"

        CompletedProcess ->
            "completed"


encodeMeta : { a | version : Int, createdAt : String, updatedAt : String } -> List ( String, E.Value )
encodeMeta item =
    [ ( "version", E.int item.version ), ( "created_at", E.string item.createdAt ), ( "updated_at", E.string item.updatedAt ) ]


encodeBool : Bool -> E.Value
encodeBool value =
    E.int
        (if value then
            1

         else
            0
        )


validateWork : Board -> Result String ()
validateWork board =
    let
        links =
            workLinks board

        validSimple item =
            case item.modalidad of
                Simple (Just link) ->
                    activityDone item || List.any (\snapshot -> snapshot.link == link) links

                _ ->
                    True
    in
    if not (List.all validSimple (Dict.values board.activities)) then
        Err "El respaldo contiene relaciones de pendientes no válidas."

    else
        case WorkDate.parse "2000-01-01" of
            Nothing ->
                Err "Fecha interna inválida."

            Just day ->
                WorkPlan.validate { actor = WorkPlan.Rolo, links = links, day = day, minute = 0, revision = board.revision } (agenda board)
