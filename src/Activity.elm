module Activity exposing (checkCopies, dependents, earliest, exists, orderedWorks, prepare, prerequisites, redirect, title, unfinished, validate, validateAgenda)

import Dict
import Domain exposing (ActivityRef(..), Board, PendingOrigin(..))
import Set
import WorkPlan


prerequisites : ActivityRef -> Board -> List ActivityRef
prerequisites ref board =
    board.activity.requirements
        |> List.filter (\edge -> edge.dependent == ref)
        |> List.map .requirement


dependents : ActivityRef -> Board -> List ActivityRef
dependents ref board =
    board.activity.requirements
        |> List.filter (\edge -> edge.requirement == ref)
        |> List.map .dependent


exists : Board -> ActivityRef -> Bool
exists board ref =
    case ref of
        PendingRef id ->
            Dict.get id board.pending
                |> Maybe.map (\item -> Domain.pendingCompletion item.fields.content /= Nothing)
                |> Maybe.withDefault False

        WorkRef id ->
            Dict.member id board.workPlan.works


title : Board -> ActivityRef -> String
title board ref =
    case ref of
        PendingRef id ->
            Dict.get id board.pending |> Maybe.map (.fields >> .content >> Domain.pendingTitle) |> Maybe.withDefault id

        WorkRef id ->
            Dict.get id board.workPlan.works |> Maybe.map .title |> Maybe.withDefault id


complete : Board -> ActivityRef -> Bool
complete board ref =
    case ref of
        PendingRef id ->
            Dict.get id board.pending |> Maybe.map (.fields >> .content >> Domain.pendingIsComplete) |> Maybe.withDefault False

        WorkRef id ->
            Dict.get id board.workPlan.works |> Maybe.map (\work -> work.status == WorkPlan.Finished) |> Maybe.withDefault False


unfinished : ActivityRef -> Board -> List ActivityRef
unfinished ref board =
    prerequisites ref board |> List.filter (not << complete board)



-- Nothing means no lower bound; Just slot is the last occupied prerequisite
-- block. A dependent must start strictly after it, not during it.


earliest : ActivityRef -> Board -> Result String (Maybe WorkPlan.Slot)
earliest ref board =
    let
        end prerequisite =
            case prerequisite of
                PendingRef _ ->
                    Err ("Espera a completar: " ++ title board prerequisite)

                WorkRef id ->
                    case Dict.get id board.workPlan.works of
                        Just work ->
                            if work.status /= WorkPlan.Open || WorkPlan.remaining work > 0 || List.isEmpty work.blocks then
                                Err ("Falta agendar o completar: " ++ work.title)

                            else
                                work.blocks
                                    |> List.filterMap
                                        (\block ->
                                            case block.state of
                                                WorkPlan.Scheduled slot ->
                                                    Just slot

                                                WorkPlan.Started slot _ ->
                                                    Just slot

                                                WorkPlan.Realized slot _ ->
                                                    Just slot

                                                WorkPlan.Unscheduled ->
                                                    Nothing
                                        )
                                    |> List.sortBy WorkPlan.slotKey
                                    |> List.reverse
                                    |> List.head
                                    |> Ok

                        Nothing ->
                            Err "El requisito ya no existe."

        latest left right =
            case ( left, right ) of
                ( Just a, Just b ) ->
                    if WorkPlan.slotKey a > WorkPlan.slotKey b then
                        Just a

                    else
                        Just b

                ( Just _, Nothing ) ->
                    left

                _ ->
                    right
    in
    unfinished ref board |> List.foldl (\requirement result -> Result.map2 latest (end requirement) result) (Ok Nothing)


orderedWorks : Board -> List WorkPlan.Work
orderedWorks board =
    board.activity.workOrder |> List.filterMap (\id -> Dict.get id board.workPlan.works)


redirect : ActivityRef -> ActivityRef -> Board -> Board
redirect source destination board =
    let
        activity =
            board.activity

        replace ref =
            if ref == source then
                destination

            else
                ref
    in
    { board | activity = { activity | requirements = List.map (\edge -> { dependent = replace edge.dependent, requirement = replace edge.requirement }) activity.requirements } }


conflicts : Board -> List Domain.Reservation
conflicts board =
    Dict.values board.workPlan.works
        |> List.concatMap
            (\work ->
                let
                    limit =
                        earliest (WorkRef work.id) board

                    invalid slot =
                        case limit of
                            Err _ ->
                                True

                            Ok Nothing ->
                                False

                            Ok (Just end) ->
                                WorkPlan.slotKey slot <= WorkPlan.slotKey end
                in
                work.blocks
                    |> List.filterMap
                        (\block ->
                            case block.state of
                                WorkPlan.Scheduled slot ->
                                    if invalid slot then
                                        Just { workId = work.id, blockId = block.id, slot = slot }

                                    else
                                        Nothing

                                _ ->
                                    Nothing
                        )
            )


validateAgenda : Board -> Result String ()
validateAgenda board =
    if List.isEmpty (conflicts board) then
        Ok ()

    else
        Err "Hay reservas anteriores al fin de sus requisitos o requisitos incompletos sin horario."



-- Compute the whole impact before committing anything. Releasing a prerequisite
-- may block its dependents too, so repeat until no conflicting reservation remains.


prepare : Board -> Board -> Result String ( Board, Domain.Impact )
prepare original changed =
    let
        activity =
            changed.activity

        removed =
            activity.requirements |> List.filter (\edge -> not (exists changed edge.dependent && exists changed edge.requirement))

        cleaned =
            { changed
                | activity =
                    { activity
                        | requirements = List.filter (\edge -> not (List.member edge removed)) activity.requirements
                        , workOrigins = Dict.filter (\id origin -> Dict.member id changed.workPlan.works && originExists origin changed) activity.workOrigins
                    }
            }

        release board accumulated =
            let
                invalid =
                    conflicts board

                existed reservation =
                    Dict.get reservation.workId original.workPlan.works
                        |> Maybe.map (\work -> List.any (\block -> block.id == reservation.blockId && block.state == WorkPlan.Scheduled reservation.slot) work.blocks)
                        |> Maybe.withDefault False

                clear work =
                    if List.any (\reservation -> reservation.workId == work.id) invalid then
                        { work
                            | version = work.version + 1
                            , blocks =
                                List.map
                                    (\block ->
                                        if List.any (\reservation -> reservation.workId == work.id && reservation.blockId == block.id) invalid then
                                            { block | state = WorkPlan.Unscheduled }

                                        else
                                            block
                                    )
                                    work.blocks
                        }

                    else
                        work

                plan =
                    board.workPlan
            in
            if List.isEmpty invalid then
                Ok ( board, { releases = List.sortBy (\r -> r.workId ++ ":" ++ r.blockId) accumulated, removed = List.filter (\edge -> exists changed edge.dependent && not (exists changed edge.requirement)) removed } )

            else if not (List.all existed invalid) then
                Err "Completa o agenda todos los requisitos y coloca el trabajo después de su último bloque."

            else
                release { board | workPlan = { plan | works = Dict.map (\_ -> clear) plan.works } } (accumulated ++ invalid)
    in
    validate cleaned |> Result.andThen (\_ -> release cleaned [])


originExists : PendingOrigin -> Board -> Bool
originExists origin board =
    case origin of
        ProcessTask processId _ ->
            Dict.member processId board.processes

        Standalone ->
            False


key : ActivityRef -> String
key ref =
    case ref of
        PendingRef id ->
            "pending:" ++ id

        WorkRef id ->
            "work:" ++ id



-- A visited path is local to each walk: shared prerequisites are not cycles.


cyclic : Board -> Set.Set String -> ActivityRef -> Bool
cyclic board path ref =
    if Set.member (key ref) path then
        True

    else
        prerequisites ref board |> List.any (cyclic board (Set.insert (key ref) path))



-- A deleted work keeps provenance, but only one live copy may own completion.


checkCopies : Board -> Result String Board
checkCopies board =
    let
        origins =
            Domain.activeWorkOrigins board
                ++ (Dict.values board.pending
                        |> List.filter (\item -> not item.deleted && item.fields.owner == Domain.Rolando)
                        |> List.map .origin
                   )

        keys =
            List.filterMap
                (\origin ->
                    case origin of
                        ProcessTask processId taskId ->
                            Just ( processId, taskId )

                        Standalone ->
                            Nothing
                )
                origins
    in
    if Set.size (Set.fromList keys) == List.length keys then
        Ok board

    else
        Err "La actividad del proceso ya tiene un pendiente o trabajo activo de Rolo."


validate : Board -> Result String ()
validate board =
    let
        edges =
            board.activity.requirements

        edgeKeys =
            List.map (\edge -> key edge.dependent ++ "/" ++ key edge.requirement) edges

        unique values =
            Set.size (Set.fromList values) == List.length values

        validOrigin ( id, origin ) =
            case ( Dict.get id board.workPlan.works, origin ) of
                ( Just work, ProcessTask processId taskId ) ->
                    work.link
                        == WorkPlan.ProcessLink processId
                        && (Dict.get processId board.processes
                                |> Maybe.map (\process -> List.any (\task -> task.id == taskId && List.member Domain.Rolando (Domain.taskOwners task)) (Domain.tasks process.fields.kind))
                                |> Maybe.withDefault False
                           )

                _ ->
                    False
    in
    if not (unique edgeKeys) || List.any (\edge -> edge.dependent == edge.requirement || not (exists board edge.dependent && exists board edge.requirement)) edges then
        Err "Hay requisitos duplicados, propios o inexistentes."

    else if List.any (\edge -> cyclic board Set.empty edge.dependent) edges then
        Err "Los requisitos forman una cadena circular."

    else if not (unique board.activity.workOrder) || Set.fromList board.activity.workOrder /= Set.fromList (Dict.keys board.workPlan.works) then
        Err "El orden de trabajos debe contener cada trabajo exactamente una vez."

    else if not (List.all validOrigin (Dict.toList board.activity.workOrigins)) then
        Err "El origen de actividad de un trabajo no es válido."

    else
        checkCopies board |> Result.map (always ())
