module Domain exposing (..)

import Dict exposing (Dict)
import WorkDate
import WorkPlan as W


type User
    = UserOne
    | UserTwo


type Review
    = Reviewed
    | NeedsReview User


type Category
    = Ventex
    | Contractor
    | Personal


type Kind
    = OpportunityKind
    | Responsibility


type Owner
    = Rolando
    | Dot
    | Others


type Completion
    = Todo
    | Done


type Rating
    = One
    | Two
    | Three
    | Four
    | Five


type ProcessStatus
    = ActiveProcess
    | CompletedProcess


type Target
    = New
    | Existing Ref


type SaveState
    = Ready
    | Saving



-- Box pauses visibility without replacing approval, completion or process links.


type Location
    = OnBoard
    | InBox


type alias Ref =
    { id : String, version : Int }


type alias Placement =
    { x : Rating, y : Rating, dx : Float, dy : Float }


type alias OpportunityFields =
    { title : String
    , category : Category
    , kind : Kind
    , x : Rating
    , y : Rating
    , z : Rating
    , notes : String
    , source : String
    , proposed : Bool
    }


type CompletionProposal
    = NoCompletionProposal
    | CompletionProposed


type OpportunityStatus
    = ActiveOpportunity CompletionProposal
    | DiscardedOpportunity
    | CompletedOpportunity


type alias Opportunity =
    { id : String
    , fields : OpportunityFields
    , dx : Float
    , dy : Float
    , status : OpportunityStatus
    , version : Int
    , createdAt : String
    , updatedAt : String
    , review : Review
    , location : Location
    }


type PendingStatus
    = AwaitingApproval User
    | Approved
    | CompletedBy User Review
    | LegacyCompleted


type PendingContent
    = PendingTask String PendingStatus
    | Separator String


type alias PendingFields =
    { content : PendingContent, owner : Owner }


type alias PendingShift =
    { revision : Int, steps : Int }


type PendingMove
    = KeepPosition
    | ShiftPosition PendingShift


type CompletionEdit
    = KeepCompletion
    | ChangeCompletion Completion


type PendingOrigin
    = Standalone
    | ProcessTask String String


type alias Pending =
    { id : String
    , fields : PendingFields
    , deleted : Bool
    , version : Int
    , createdAt : String
    , updatedAt : String
    , position : Int
    , origin : PendingOrigin
    , location : Location
    }


-- Pending and work views project from the same persisted record.
type alias Actividad =
    { id : String
    , title : String
    , owner : Owner
    , modalidad : Modalidad
    , status : PendingStatus
    , deleted : Bool
    , version : Int
    , createdAt : String
    , updatedAt : String
    , position : Int
    , origin : PendingOrigin
    , location : Location
    }


type Modalidad
    = Simple (Maybe W.Link)
    | Trabajo W.Link (List W.Block)
    | Cita (Maybe W.Link) (List W.Block)
    | Separador


type alias TemplateTask =
    { id : String
    , title : String
    , owner : Owner
    , requires : List String
    }


type alias ProcessTemplateFields =
    { name : String
    , tasks : List TemplateTask
    }


type alias ProcessTemplate =
    { id : String
    , name : String
    , tasks : List TemplateTask
    , version : Int
    , createdAt : String
    , updatedAt : String
    }


type alias ProcessFields =
    { client : String
    , templateId : String
    , startDate : String
    , context : String
    }


type alias Process =
    { id : String
    , fields : ProcessFields
    , templateName : String
    , status : ProcessStatus
    , version : Int
    , createdAt : String
    , updatedAt : String
    }



-- A dependency names the same record in either modality.


type ActivityFilter
    = AllActivities
    | OpportunityFilter String
    | ProcessFilter String
    | UnlinkedPending


type ActivityRef
    = ActivityRef String


type alias Requirement =
    { dependent : ActivityRef, requirement : ActivityRef }


type alias Reservation =
    { workId : String, blockId : String, slot : W.Slot }


type alias Impact =
    { releases : List Reservation, removed : List Requirement }


type ActivityTarget
    = PendingTarget Ref
    | WorkTarget Ref


type alias DailySlot =
    { day : WorkDate.Day
    , hour : Int -- 7..22 (representa 07:00..22:00)
    }


type alias ActivityState =
    { requirements : List Requirement
    , workOrder : List String
    , dailySlots : Dict String DailySlot
    }


type alias Board =
    { opportunities : Dict String Opportunity
    , activities : Dict String Actividad
    , processes : Dict String Process
    , processTemplates : Dict String ProcessTemplate
    , nextId : Int
    , revision : Int
    , pendingOrderRevision : Int
    , schedule : W.Agenda
    , activity : ActivityState
    }



-- Historical tables remain on the backend and are included in full exports.


type alias Archive =
    { checks : String, snapshots : String }


type Change
    = SaveOpportunity Target OpportunityFields
    | MoveOpportunity Ref Placement
    | ValidateOpportunity Ref
    | ConfirmOpportunity Ref
    | RemoveOpportunity Ref
    | RestoreOpportunity Ref
    | SuggestCompletion Ref CompletionProposal
    | CompleteOpportunity Ref
    | PurgeOpportunity Ref
    | SavePending Target PendingFields PendingMove CompletionEdit
    | MovePending Ref PendingShift
    | TogglePending Ref
    | RejectPendingCompletion Ref
    | ConfirmPending Ref
    | RemovePending Ref
    | RestorePending Ref
    | PurgePending Ref
    | PurgeCompleted Owner Ref
    | PurgeAllCompleted Owner (List Ref)
    | PurgeSeparator Ref
    | CreateProcess ProcessFields
    | CompleteProcess Ref
    | PurgeProcess Ref
    | SaveProcessTemplate Target ProcessTemplateFields
    | DeleteProcessTemplate Ref
    | BoxOpportunity Ref
    | BoxPending Ref
    | ReactivateOpportunity Ref
    | ReactivatePending Ref
    | ReactivateAll Int
    | ReactivatePendingBox Int
    | ReactivateOpportunityBox Int
    | WorkChange W.Command
    | SetPendingLink Ref (Maybe W.Link)
    | SaveLinkedPending Target PendingFields PendingMove CompletionEdit (Maybe W.Link)
    | SaveRelatedPending Target PendingFields PendingMove CompletionEdit OpportunityFields
    | SetRequirements Int ActivityTarget (List ActivityRef)
    | ConvertToWork Int Ref W.Link Int
    | ConvertToPending Int Ref
    | MoveWork Int Ref Int
    | ConfirmImpact Int Impact Change
    | AssignDailySlot Ref WorkDate.Day Int
    | ClearDailySlot Ref
    | PurgeOldCompleted Owner
    | BoxWork Ref
    | ReactivateWork Ref
    | MovePendingToPosition Ref Int Int -- (ref, expectedOrderRevision, targetPosition 0-based)


empty : Board
empty =
    { opportunities = Dict.empty
    , activities = Dict.empty
    , processes = Dict.empty
    , processTemplates = defaultTemplates
    , nextId = 1
    , revision = 0
    , pendingOrderRevision = 0
    , schedule = W.emptyAgenda
    , activity = { requirements = [], workOrder = [], dailySlots = Dict.empty }
    }


emptyArchive : Archive
emptyArchive =
    { checks = "[]", snapshots = "[]" }


opportunityActive : Opportunity -> Bool
opportunityActive item =
    item.location
        == OnBoard
        && (case item.status of
                ActiveOpportunity _ ->
                    True

                _ ->
                    False
           )


opportunityDiscarded : Opportunity -> Bool
opportunityDiscarded item =
    item.status == DiscardedOpportunity


opportunityComplete : Opportunity -> Bool
opportunityComplete item =
    item.status == CompletedOpportunity


completionSuggested : Opportunity -> Bool
completionSuggested item =
    item.status == ActiveOpportunity CompletionProposed


pendingTitle : PendingContent -> String
pendingTitle content =
    case content of
        PendingTask title _ ->
            title

        Separator title ->
            title


pendingCompletion : PendingContent -> Maybe Completion
pendingCompletion content =
    case content of
        PendingTask _ status ->
            case status of
                CompletedBy _ _ ->
                    Just Done

                LegacyCompleted ->
                    Just Done

                _ ->
                    Just Todo

        Separator _ ->
            Nothing


pendingApproval : PendingContent -> Maybe User
pendingApproval content =
    case content of
        PendingTask _ (AwaitingApproval reviewer) ->
            Just reviewer

        _ ->
            Nothing



-- Rolo may complete Dot's tasks directly; completion still requires Dot's review.


mayCompleteUnapproved : User -> Owner -> Bool
mayCompleteUnapproved actor owner =
    actor == UserOne && owner == Dot


pendingReview : PendingContent -> Review
pendingReview content =
    case content of
        PendingTask _ (CompletedBy _ review) ->
            review

        _ ->
            Reviewed


pendingIsComplete : PendingContent -> Bool
pendingIsComplete content =
    case content of
        PendingTask _ (CompletedBy _ Reviewed) ->
            True

        PendingTask _ LegacyCompleted ->
            True

        _ ->
            False


orderedPending : Owner -> Board -> List Pending
orderedPending owner board =
    Dict.values (pendings board)
        |> List.filter (\item -> not item.deleted && (item.location == InBox || not (pendingIsComplete item.fields.content)) && item.fields.owner == owner)
        |> List.sortBy (\item -> ( item.position, item.createdAt, item.id ))


completedPending : Owner -> Board -> List Pending
completedPending owner board =
    Dict.values (pendings board)
        |> List.filter (\item -> item.location == OnBoard && not item.deleted && pendingIsComplete item.fields.content && item.fields.owner == owner)
        |> List.sortBy (\item -> ( item.updatedAt, item.id ))
        |> List.reverse



-- Reserve every boxed position, including completed tasks; only active board tasks are rendered.


visiblePending : Owner -> Board -> List Pending
visiblePending owner board =
    orderedPending owner board |> List.filter (\item -> item.location == OnBoard)


userName : User -> String
userName user =
    case user of
        UserOne ->
            "Rolo"

        UserTwo ->
            "Dot"


ref : { a | id : String, version : Int } -> Ref
ref item =
    { id = item.id, version = item.version }


rating : Rating -> Int
rating value =
    case value of
        One ->
            1

        Two ->
            2

        Three ->
            3

        Four ->
            4

        Five ->
            5


fromRating : Int -> Rating
fromRating value =
    if value <= 1 then
        One

    else if value == 2 then
        Two

    else if value == 3 then
        Three

    else if value == 4 then
        Four

    else
        Five


categoryLabel : Category -> String
categoryLabel value =
    case value of
        Ventex ->
            "Ventex"

        Contractor ->
            "Contratista"

        Personal ->
            "Personal"


kindLabel : Kind -> String
kindLabel value =
    case value of
        OpportunityKind ->
            "Oportunidad"

        Responsibility ->
            "Responsabilidad"


ownerLabel : Owner -> String
ownerLabel value =
    case value of
        Rolando ->
            "Rolo"

        Dot ->
            "Dot"

        Others ->
            "Otros"


newOtiTemplateId : String
newOtiTemplateId =
    "tpl-nueva-oti"


deliveriesTemplateId : String
deliveriesTemplateId =
    "tpl-entregas"


defaultTemplateTime : String
defaultTemplateTime =
    "2026-01-01T00:00:00.000Z"


-- Initial editable templates seeded on empty boards, migrations and v1-v7 imports.


defaultTemplates : Dict String ProcessTemplate
defaultTemplates =
    Dict.fromList
        [ ( newOtiTemplateId
          , { id = newOtiTemplateId
            , name = "Nueva OTI"
            , tasks =
                [ { id = "oti-01", title = "Comparar OC y cotización", owner = Dot, requires = [] }
                , { id = "oti-02", title = "Resolver diferencias", owner = Rolando, requires = [ "oti-01" ] }
                , { id = "oti-03", title = "Crear OTI en Ventex", owner = Rolando, requires = [ "oti-02" ] }
                , { id = "oti-04", title = "Cotejar OTI", owner = Dot, requires = [ "oti-03" ] }
                , { id = "oti-05", title = "Preparar acuse de OC", owner = Dot, requires = [ "oti-04" ] }
                , { id = "oti-06", title = "Enviar acuse", owner = Rolando, requires = [ "oti-05" ] }
                , { id = "oti-07", title = "Confirmar equipo de Asana", owner = Rolando, requires = [ "oti-04" ] }
                , { id = "oti-08", title = "Crear proyecto de Asana", owner = Dot, requires = [ "oti-07" ] }
                , { id = "oti-09", title = "Aportar documentos faltantes", owner = Rolando, requires = [ "oti-08" ] }
                , { id = "oti-10", title = "Organizar expediente", owner = Dot, requires = [ "oti-09" ] }
                , { id = "oti-11", title = "Confirmar datos de venta", owner = Rolando, requires = [ "oti-10" ] }
                , { id = "oti-12", title = "Preparar JSON de ventas", owner = Dot, requires = [ "oti-11" ] }
                , { id = "oti-13", title = "Solicitar factura de anticipo", owner = Dot, requires = [ "oti-04" ] }
                , { id = "oti-14", title = "Preparar solicitud REPSE", owner = Dot, requires = [ "oti-04" ] }
                , { id = "oti-15", title = "Enviar solicitud REPSE", owner = Rolando, requires = [ "oti-14" ] }
                , { id = "oti-16", title = "Proporcionar REPSE", owner = Others, requires = [ "oti-15" ] }
                , { id = "oti-17", title = "Verificar y guardar REPSE", owner = Dot, requires = [ "oti-16" ] }
                ]
            , version = 1
            , createdAt = defaultTemplateTime
            , updatedAt = defaultTemplateTime
            }
          )
        , ( deliveriesTemplateId
          , { id = deliveriesTemplateId
            , name = "Entregas"
            , tasks =
                [ { id = "entrega-01-otros", title = "Materiales Disponibles (Otros)", owner = Others, requires = [] }
                , { id = "entrega-01-dot", title = "Materiales Disponibles (Dot)", owner = Dot, requires = [ "entrega-01-otros" ] }
                , { id = "entrega-01-rolo", title = "Materiales Disponibles (Rolo)", owner = Rolando, requires = [ "entrega-01-dot" ] }
                , { id = "entrega-02-dot", title = "Integrar expediente (Dot)", owner = Dot, requires = [ "entrega-01-rolo" ] }
                , { id = "entrega-02-rolo", title = "Integrar expediente (Rolo)", owner = Rolando, requires = [ "entrega-02-dot" ] }
                , { id = "entrega-03-rolo", title = "Definir forma de envío", owner = Rolando, requires = [ "entrega-02-rolo" ] }
                , { id = "entrega-04-dot", title = "Amarrar cuentas (Dot)", owner = Dot, requires = [ "entrega-03-rolo" ] }
                , { id = "entrega-04-rolo", title = "Amarrar cuentas (Rolo)", owner = Rolando, requires = [ "entrega-04-dot" ] }
                , { id = "entrega-04-otros", title = "Amarrar cuentas (Otros)", owner = Others, requires = [ "entrega-04-rolo" ] }
                , { id = "entrega-05-dot", title = "Aviso de envío (Dot)", owner = Dot, requires = [ "entrega-04-otros" ] }
                , { id = "entrega-05-rolo", title = "Aviso de envío (Rolo)", owner = Rolando, requires = [ "entrega-05-dot" ] }
                , { id = "entrega-05-otros", title = "Aviso de envío (Otros)", owner = Others, requires = [ "entrega-05-rolo" ] }
                , { id = "entrega-06-dot", title = "Documentos de envío (Dot)", owner = Dot, requires = [ "entrega-05-rolo" ] }
                , { id = "entrega-06-rolo", title = "Documentos de envío (Rolo)", owner = Rolando, requires = [ "entrega-06-dot" ] }
                , { id = "entrega-07-dot", title = "Instrucciones de embarque (Dot)", owner = Dot, requires = [ "entrega-06-rolo" ] }
                , { id = "entrega-07-rolo", title = "Instrucciones de embarque (Rolo)", owner = Rolando, requires = [ "entrega-07-dot" ] }
                , { id = "entrega-07-otros", title = "Instrucciones de embarque (Otros)", owner = Others, requires = [ "entrega-07-rolo" ] }
                , { id = "entrega-08-dot", title = "Confirmación de embarque (Dot)", owner = Dot, requires = [ "entrega-07-otros" ] }
                , { id = "entrega-08-rolo", title = "Confirmación de embarque (Rolo)", owner = Rolando, requires = [ "entrega-08-dot" ] }
                , { id = "entrega-10-dot", title = "JSON de cobranza para Comisiones (Dot)", owner = Dot, requires = [ "entrega-08-rolo" ] }
                , { id = "entrega-10-rolo", title = "JSON de cobranza para Comisiones (Rolo)", owner = Rolando, requires = [ "entrega-10-dot" ] }
                ]
            , version = 1
            , createdAt = defaultTemplateTime
            , updatedAt = defaultTemplateTime
            }
          )
        ]


activityId : ActivityRef -> String
activityId (ActivityRef id) =
    id


activityLink : Actividad -> Maybe W.Link
activityLink item =
    case item.modalidad of
        Simple link ->
            link

        Trabajo link _ ->
            Just link

        Cita link _ ->
            link

        Separador ->
            Nothing


activityDone : Actividad -> Bool
activityDone item =
    case item.modalidad of
        Trabajo _ _ ->
            case item.status of
                CompletedBy _ _ ->
                    True

                LegacyCompleted ->
                    True

                _ ->
                    False

        Cita _ _ ->
            case item.status of
                CompletedBy _ _ ->
                    True

                LegacyCompleted ->
                    True

                _ ->
                    False

        _ ->
            pendingIsComplete (PendingTask item.title item.status)


boxedWorks : Board -> List Actividad
boxedWorks board =
    Dict.values board.activities
        |> List.filter
            (\item ->
                not item.deleted
                    && item.location
                    == InBox
                    && not (activityDone item)
                    && (case item.modalidad of
                            Trabajo _ _ ->
                                True

                            Cita _ _ ->
                                True

                            _ ->
                                False
                       )
            )
        |> List.sortWith
            (\a b ->
                case compare b.updatedAt a.updatedAt of
                    EQ ->
                        compare a.id b.id

                    order ->
                        order
            )


workHasRealized : W.Work -> Bool
workHasRealized work =
    List.any
        (\block ->
            case block.state of
                W.Realized _ _ ->
                    True

                W.Started _ _ ->
                    True

                _ ->
                    False
        )
        work.blocks


activityHasRealized : Actividad -> Bool
activityHasRealized item =
    case asWork item of
        Just work ->
            workHasRealized work

        Nothing ->
            False


asPending : Actividad -> Maybe Pending
asPending item =
    let
        row content =
            Pending item.id (PendingFields content item.owner) item.deleted item.version item.createdAt item.updatedAt item.position item.origin item.location
    in
    case item.modalidad of
        Simple _ ->
            Just (row (PendingTask item.title item.status))

        Separador ->
            Just (row (Separator item.title))

        _ ->
            Nothing


pendings : Board -> Dict String Pending
pendings board =
    Dict.foldl (\id item rows -> asPending item |> Maybe.map (\row -> Dict.insert id row rows) |> Maybe.withDefault rows) Dict.empty board.activities


putPending : Pending -> Board -> Board
putPending item board =
    let
        ( modalidad, status ) =
            case item.fields.content of
                PendingTask _ value ->
                    ( Simple (pendingLink board item), value )

                Separator _ ->
                    ( Separador, Approved )

        activity =
            Actividad item.id (pendingTitle item.fields.content) item.fields.owner modalidad status item.deleted item.version item.createdAt item.updatedAt item.position item.origin item.location
    in
    { board | activities = Dict.insert item.id activity board.activities }


asWork : Actividad -> Maybe W.Work
asWork item =
    let
        row relation blocks =
            { id = item.id
            , title = item.title
            , relation = relation
            , blocks = blocks
            , version = item.version
            , notice =
                case item.status of
                    AwaitingApproval UserOne ->
                        W.DotChanged

                    CompletedBy _ (NeedsReview UserOne) ->
                        W.DotChanged

                    _ ->
                        W.Clear
            , status =
                if item.deleted then
                    W.Deleted

                else if activityDone item then
                    W.Finished

                else
                    W.Open
            , inBox = item.location == InBox
            }
    in
    case item.modalidad of
        Trabajo link blocks ->
            Just (row (W.WorkRelation link) blocks)

        Cita link blocks ->
            Just (row (W.AppointmentRelation link) blocks)

        _ ->
            Nothing


works : Board -> Dict String W.Work
works board =
    Dict.foldl (\id item rows -> asWork item |> Maybe.map (\row -> Dict.insert id row rows) |> Maybe.withDefault rows) Dict.empty board.activities


agenda : Board -> W.Model
agenda board =
    W.withWorks (works board) board.schedule


putWork : String -> W.Work -> Board -> Board
putWork now work board =
    let
        modalidad =
            case work.relation of
                W.WorkRelation link ->
                    Trabajo link work.blocks

                W.AppointmentRelation link ->
                    Cita link work.blocks

        entry =
            Dict.get work.id board.activities
                |> Maybe.withDefault (Actividad work.id work.title Rolando modalidad Approved False work.version now now 0 Standalone OnBoard)

        status =
            case work.status of
                W.Open ->
                    if work.notice == W.DotChanged then
                        AwaitingApproval UserOne

                    else
                        Approved

                W.Finished ->
                    if work.notice == W.DotChanged then
                        CompletedBy UserTwo (NeedsReview UserOne)

                    else
                        CompletedBy UserOne Reviewed

                W.Deleted ->
                    if work.notice == W.DotChanged then
                        AwaitingApproval UserOne

                    else if entry.status == AwaitingApproval UserOne then
                        Approved

                    else
                        entry.status
    in
    { board
        | activities =
            Dict.insert work.id
                { entry
                    | title = work.title
                    , modalidad = modalidad
                    , status = status
                    , deleted = work.status == W.Deleted
                    , version = work.version
                    , updatedAt = now
                }
                board.activities
    }


-- The scheduling engine works on a projection; commit only changed work rows.
setAgenda : String -> W.Model -> Board -> Board
setAgenda now model board =
    let
        retain id item =
            case asWork item of
                Just _ ->
                    Dict.member id model.works

                Nothing ->
                    True

        save id work acc =
            case Dict.get id board.activities |> Maybe.andThen asWork of
                Just previous ->
                    if previous == work then
                        acc

                    else
                        putWork now work acc

                Nothing ->
                    putWork now work acc
    in
    Dict.foldl save
        { board | schedule = W.toAgenda model, activities = Dict.filter retain board.activities }
        model.works


linkedActivities : W.Link -> Board -> List Actividad
linkedActivities link board =
    Dict.values board.activities
        |> List.filter (\item -> not item.deleted && activityLink item == Just link)


processProgress : Board -> String -> { done : Int, total : Int }
processProgress board processId =
    let
        linked =
            linkedActivities (W.ProcessLink processId) board
    in
    { done = List.length (List.filter activityDone linked), total = List.length linked }


pendingLink : Board -> Pending -> Maybe W.Link
pendingLink board pending =
    case pending.origin of
        ProcessTask processId _ ->
            Just (W.ProcessLink processId)

        Standalone ->
            Dict.get pending.id board.activities |> Maybe.andThen activityLink


workLinks : Board -> List W.Snapshot
workLinks board =
    let
        opportunity item =
            { link = W.OpportunityLink item.id
            , title = item.fields.title
            , color =
                case ( item.fields.category, item.fields.kind ) of
                    ( Ventex, OpportunityKind ) ->
                        W.VentexOpportunity

                    ( Ventex, Responsibility ) ->
                        W.VentexResponsibility

                    ( Contractor, OpportunityKind ) ->
                        W.ContractorOpportunity

                    ( Contractor, Responsibility ) ->
                        W.ContractorResponsibility

                    ( Personal, OpportunityKind ) ->
                        W.PersonalOpportunity

                    ( Personal, Responsibility ) ->
                        W.PersonalResponsibility
            }

        process item =
            { link = W.ProcessLink item.id, title = item.fields.client, color = W.ProcessColor }
    in
    List.map opportunity (Dict.values board.opportunities) ++ List.map process (Dict.values board.processes)
