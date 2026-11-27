module Activity exposing (checkCopies, dependents, earliest, exists, orderedWorks, prepare, prerequisites, title, unfinished, validate, validateAgenda)

import Dict
import Domain exposing (ActivityRef(..), Board, Modalidad(..), PendingOrigin(..))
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
exists board (ActivityRef id) =
    Dict.get id board.activities
        |> Maybe.map (\item -> item.modalidad /= Separador)
        |> Maybe.withDefault False


title : Board -> ActivityRef -> String
title board (ActivityRef id) =
    Dict.get id board.activities |> Maybe.map .title |> Maybe.withDefault id


complete : Board -> ActivityRef -> Bool
complete board (ActivityRef id) =
    Dict.get id board.activities
        |> Maybe.map (\item -> item.deleted || Domain.activityDone item)
        |> Maybe.withDefault False


unfinished : ActivityRef -> Board -> List ActivityRef
unfinished ref board =
    prerequisites ref board |> List.filter (not << complete board)



-- Nothing means no lower bound; Just slot is the last occupied prerequisite
-- block. A dependent must start strictly after it, not during it.


earliest : ActivityRef -> Board -> Result String (Maybe WorkPlan.Slot)
earliest ref board =
    let
        end prerequisite =
            case Dict.get (Domain.activityId prerequisite) board.activities |> Maybe.andThen Domain.asWork of
                Just work ->
                    if work.status /= WorkPlan.Open || WorkPlan.remaining work > 0 || List.isEmpty work.blocks then
                        Err ("Falta agendar o completar: " ++ work.title)

                    else
                        work.blocks
                            |> List.filterMap (.state >> WorkPlan.stateSlot)
                            |> List.sortBy WorkPlan.slotKey
                            |> List.reverse
                            |> List.head
                            |> Ok

                Nothing ->
                    Err ("Espera a completar: " ++ title board prerequisite)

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
    let
        works =
            Domain.works board
    in
    board.activity.workOrder |> List.filterMap (\id -> Dict.get id works)


conflicts : Board -> List Domain.Reservation
conflicts board =
    Dict.values (Domain.works board)
        |> List.concatMap
            (\work ->
                let
                    limit =
                        earliest (ActivityRef work.id) board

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


prepare : String -> Board -> Board -> Result String ( Board, Domain.Impact )
prepare now original changed =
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
                    }
            }

        release board accumulated =
            let
                invalid =
                    conflicts board

                existed reservation =
                    Dict.get reservation.workId original.activities
                        |> Maybe.andThen Domain.asWork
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
                    Domain.agenda board
            in
            if List.isEmpty invalid then
                Ok ( board, { releases = List.sortBy (\r -> r.workId ++ ":" ++ r.blockId) accumulated, removed = List.filter (\edge -> exists changed edge.dependent && not (exists changed edge.requirement)) removed } )

            else if not (List.all existed invalid) then
                Err "Completa o agenda todos los requisitos y coloca el trabajo después de su último bloque."

            else
                release (Domain.setAgenda now { plan | works = Dict.map (\_ -> clear) plan.works } board) (accumulated ++ invalid)
    in
    validate cleaned |> Result.andThen (\_ -> release cleaned [])






-- A visited path is local to each walk: shared prerequisites are not cycles.


cyclic : Board -> Set.Set String -> ActivityRef -> Bool
cyclic board path ref =
    if Set.member (Domain.activityId ref) path then
        True

    else
        prerequisites ref board |> List.any (cyclic board (Set.insert (Domain.activityId ref) path))



-- A deleted work keeps provenance, but only one live copy may own completion.


checkCopies : Board -> Result String Board
checkCopies board =
    let
        origins =
            Dict.values board.activities
                |> List.filter (\item -> not item.deleted && item.owner == Domain.Rolando)
                |> List.map .origin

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
            List.map (\edge -> ( Domain.activityId edge.dependent, Domain.activityId edge.requirement )) edges

        unique values =
            Set.size (Set.fromList values) == List.length values

        validOrigin item =
            case item.origin of
                ProcessTask processId _ ->
                    Domain.activityLink item == Just (WorkPlan.ProcessLink processId) && Dict.member processId board.processes

                Standalone ->
                    True
    in
    if not (unique edgeKeys) || List.any (\edge -> edge.dependent == edge.requirement || not (exists board edge.dependent && exists board edge.requirement)) edges then
        Err "Hay requisitos duplicados, propios o inexistentes."

    else if List.any (\edge -> cyclic board Set.empty edge.dependent) edges then
        Err "Los requisitos forman una cadena circular."

    else if not (unique board.activity.workOrder) || Set.fromList board.activity.workOrder /= Set.fromList (Dict.keys (Domain.works board)) then
        Err "El orden de trabajos debe contener cada trabajo exactamente una vez."

    else if not (List.all validOrigin (Dict.values board.activities)) then
        Err "El origen de una actividad no corresponde a su proceso."

    else
        checkCopies board |> Result.map (always ())
