module Evergreen.Migrate.V4 exposing (backendModel, backendMsg, frontendModel, frontendMsg, toBackend, toFrontend)

import Dict
import Evergreen.V3.Domain
import Evergreen.V3.Types
import Evergreen.V4.Domain
import Evergreen.V4.Types
import Evergreen.V4.WorkPlan
import Lamdera.Migrations exposing (ModelMigration(..), MsgMigration(..))



-- Production is V3; lamdera check validates this V3 -> V4 transition.
-- Preserve existing records and Box locations, reserving completed Box positions.


backendModel : Evergreen.V3.Types.BackendModel -> ModelMigration Evergreen.V4.Types.BackendModel Evergreen.V4.Types.BackendMsg
backendModel old =
    ModelMigrated ( backend old, Cmd.none )



-- Reopen the UI instead of replaying old drafts, requests or completion timers
-- against the new work planner and related pending editor.
-- The backend retains sessions, all board states and the complete archive.


frontendModel : Evergreen.V3.Types.FrontendModel -> ModelMigration Evergreen.V4.Types.FrontendModel Evergreen.V4.Types.FrontendMsg
frontendModel old =
    ModelMigrated
        ( { key = old.key
          , login = Evergreen.V4.Types.SignedOut { username = "", password = "", error = Just "La aplicación se actualizó. Vuelve a entrar." }
          , nextRequest = old.nextRequest + 1
          , theme = theme old.theme
          }
        , Cmd.none
        )


backendMsg : Evergreen.V3.Types.BackendMsg -> MsgMigration Evergreen.V4.Types.BackendMsg Evergreen.V4.Types.BackendMsg
backendMsg _ =
    MsgOldValueIgnored


frontendMsg : Evergreen.V3.Types.FrontendMsg -> MsgMigration Evergreen.V4.Types.FrontendMsg Evergreen.V4.Types.FrontendMsg
frontendMsg _ =
    MsgOldValueIgnored


toBackend : Evergreen.V3.Types.ToBackend -> MsgMigration Evergreen.V4.Types.ToBackend Evergreen.V4.Types.BackendMsg
toBackend _ =
    MsgOldValueIgnored


toFrontend : Evergreen.V3.Types.ToFrontend -> MsgMigration Evergreen.V4.Types.ToFrontend Evergreen.V4.Types.FrontendMsg
toFrontend _ =
    MsgOldValueIgnored


backend : Evergreen.V3.Types.BackendModel -> Evergreen.V4.Types.BackendModel
backend old =
    { board = old.board |> board
    , archive = old.archive |> archive
    , sessions = old.sessions |> Dict.map (\_ -> session)
    , clients = old.clients
    }


applicability : Evergreen.V3.Domain.Applicability -> Evergreen.V4.Domain.Applicability
applicability old =
    case old of
        Evergreen.V3.Domain.Applicable ->
            Evergreen.V4.Domain.Applicable

        Evergreen.V3.Domain.NotApplicable ->
            Evergreen.V4.Domain.NotApplicable


archive : Evergreen.V3.Domain.Archive -> Evergreen.V4.Domain.Archive
archive old =
    old


board : Evergreen.V3.Domain.Board -> Evergreen.V4.Domain.Board
board old =
    let
        migratedPending =
            old.pending |> Dict.map (\_ -> pending)

        indexedPending =
            reindexPending migratedPending
    in
    { opportunities = old.opportunities |> Dict.map (\_ -> opportunity)
    , pending = indexedPending
    , processes = old.processes |> Dict.map (\_ -> process)
    , nextId = old.nextId
    , revision = old.revision
    , pendingOrderRevision =
        if indexedPending == migratedPending then
            old.pendingOrderRevision

        else
            old.pendingOrderRevision + 1
    , workPlan = { works = Dict.empty, unavailable = Dict.empty, lunch = Dict.empty, proposals = Dict.empty, nextId = 1 }
    , pendingLinks = Dict.empty
    }



-- V3 imports could contain completed Box records without reserved positions.
-- Keep the old relative order while assigning every reserved slot a unique index.


reindexPending : Dict.Dict String Evergreen.V4.Domain.Pending -> Dict.Dict String Evergreen.V4.Domain.Pending
reindexPending items =
    List.foldl
        (\itemOwner result ->
            Dict.values result
                |> List.filter (\item -> item.fields.owner == itemOwner && reservesPosition item)
                |> List.sortBy (\item -> ( item.position, item.createdAt, item.id ))
                |> List.indexedMap (\position item -> { item | position = position })
                |> List.foldl (\item indexed -> Dict.insert item.id item indexed) result
        )
        items
        [ Evergreen.V4.Domain.Rolando, Evergreen.V4.Domain.Dot, Evergreen.V4.Domain.Others ]


reservesPosition : Evergreen.V4.Domain.Pending -> Bool
reservesPosition item =
    if item.deleted then
        False

    else if item.location == Evergreen.V4.Domain.InBox then
        True

    else
        case item.fields.content of
            Evergreen.V4.Domain.PendingTask _ (Evergreen.V4.Domain.CompletedBy _ Evergreen.V4.Domain.Reviewed) ->
                False

            Evergreen.V4.Domain.PendingTask _ Evergreen.V4.Domain.LegacyCompleted ->
                False

            _ ->
                True


category : Evergreen.V3.Domain.Category -> Evergreen.V4.Domain.Category
category old =
    case old of
        Evergreen.V3.Domain.Ventex ->
            Evergreen.V4.Domain.Ventex

        Evergreen.V3.Domain.Contractor ->
            Evergreen.V4.Domain.Contractor


closure : Evergreen.V3.Domain.Closure -> Evergreen.V4.Domain.Closure
closure old =
    case old of
        Evergreen.V3.Domain.Open ->
            Evergreen.V4.Domain.Open

        Evergreen.V3.Domain.PersonallyClosed p0 ->
            Evergreen.V4.Domain.PersonallyClosed p0


completion : Evergreen.V3.Domain.Completion -> Evergreen.V4.Domain.Completion
completion old =
    case old of
        Evergreen.V3.Domain.Todo ->
            Evergreen.V4.Domain.Todo

        Evergreen.V3.Domain.Done ->
            Evergreen.V4.Domain.Done


completionProposal : Evergreen.V3.Domain.CompletionProposal -> Evergreen.V4.Domain.CompletionProposal
completionProposal old =
    case old of
        Evergreen.V3.Domain.NoCompletionProposal ->
            Evergreen.V4.Domain.NoCompletionProposal

        Evergreen.V3.Domain.CompletionProposed ->
            Evergreen.V4.Domain.CompletionProposed


kind : Evergreen.V3.Domain.Kind -> Evergreen.V4.Domain.Kind
kind old =
    case old of
        Evergreen.V3.Domain.OpportunityKind ->
            Evergreen.V4.Domain.OpportunityKind

        Evergreen.V3.Domain.Responsibility ->
            Evergreen.V4.Domain.Responsibility


opportunity : Evergreen.V3.Domain.Opportunity -> Evergreen.V4.Domain.Opportunity
opportunity old =
    { id = old.id
    , fields = old.fields |> opportunityFields
    , dx = old.dx
    , dy = old.dy
    , status = old.status |> opportunityStatus
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    , review = old.review |> review
    , location = location old.location
    }


opportunityFields : Evergreen.V3.Domain.OpportunityFields -> Evergreen.V4.Domain.OpportunityFields
opportunityFields old =
    { title = old.title
    , category = old.category |> category
    , kind = old.kind |> kind
    , x = old.x |> rating
    , y = old.y |> rating
    , z = old.z |> rating
    , notes = old.notes
    , source = old.source
    , proposed = old.proposed
    }


opportunityStatus : Evergreen.V3.Domain.OpportunityStatus -> Evergreen.V4.Domain.OpportunityStatus
opportunityStatus old =
    case old of
        Evergreen.V3.Domain.ActiveOpportunity p0 ->
            Evergreen.V4.Domain.ActiveOpportunity (p0 |> completionProposal)

        Evergreen.V3.Domain.DiscardedOpportunity ->
            Evergreen.V4.Domain.DiscardedOpportunity

        Evergreen.V3.Domain.CompletedOpportunity ->
            Evergreen.V4.Domain.CompletedOpportunity


owner : Evergreen.V3.Domain.Owner -> Evergreen.V4.Domain.Owner
owner old =
    case old of
        Evergreen.V3.Domain.Rolando ->
            Evergreen.V4.Domain.Rolando

        Evergreen.V3.Domain.Dot ->
            Evergreen.V4.Domain.Dot

        Evergreen.V3.Domain.Others ->
            Evergreen.V4.Domain.Others


ownerState : Evergreen.V3.Domain.OwnerState -> Evergreen.V4.Domain.OwnerState
ownerState old =
    { owner = old.owner |> owner
    , completion = old.completion |> completion
    , review = old.review |> review
    }


pending : Evergreen.V3.Domain.Pending -> Evergreen.V4.Domain.Pending
pending old =
    { id = old.id
    , fields = old.fields |> pendingFields
    , deleted = old.deleted
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    , position = old.position
    , origin = old.origin |> pendingOrigin
    , location = location old.location
    }


pendingContent : Evergreen.V3.Domain.PendingContent -> Evergreen.V4.Domain.PendingContent
pendingContent old =
    case old of
        Evergreen.V3.Domain.PendingTask p0 p1 ->
            Evergreen.V4.Domain.PendingTask p0 (p1 |> pendingStatus)

        Evergreen.V3.Domain.Separator p0 ->
            Evergreen.V4.Domain.Separator p0


pendingFields : Evergreen.V3.Domain.PendingFields -> Evergreen.V4.Domain.PendingFields
pendingFields old =
    { content = old.content |> pendingContent
    , owner = old.owner |> owner
    }


pendingOrigin : Evergreen.V3.Domain.PendingOrigin -> Evergreen.V4.Domain.PendingOrigin
pendingOrigin old =
    case old of
        Evergreen.V3.Domain.Standalone ->
            Evergreen.V4.Domain.Standalone

        Evergreen.V3.Domain.ProcessTask p0 p1 ->
            Evergreen.V4.Domain.ProcessTask p0 p1


pendingStatus : Evergreen.V3.Domain.PendingStatus -> Evergreen.V4.Domain.PendingStatus
pendingStatus old =
    case old of
        Evergreen.V3.Domain.AwaitingApproval p0 ->
            Evergreen.V4.Domain.AwaitingApproval (p0 |> user)

        Evergreen.V3.Domain.Approved ->
            Evergreen.V4.Domain.Approved

        Evergreen.V3.Domain.CompletedBy p0 p1 ->
            Evergreen.V4.Domain.CompletedBy (p0 |> user)
                (p1 |> review)

        Evergreen.V3.Domain.LegacyCompleted ->
            Evergreen.V4.Domain.LegacyCompleted


process : Evergreen.V3.Domain.Process -> Evergreen.V4.Domain.Process
process old =
    { id = old.id
    , fields = old.fields |> processFields
    , status = old.status |> processStatus
    , states = old.states |> Dict.map (\_ -> taskState)
    , closure = old.closure |> closure
    , legacySummary = old.legacySummary
    , templateVersion = old.templateVersion
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    }


processFields : Evergreen.V3.Domain.ProcessFields -> Evergreen.V4.Domain.ProcessFields
processFields old =
    { client = old.client
    , kind = old.kind |> processKind
    , startDate = old.startDate
    , context = old.context
    }


processKind : Evergreen.V3.Domain.ProcessKind -> Evergreen.V4.Domain.ProcessKind
processKind old =
    case old of
        Evergreen.V3.Domain.NewOti ->
            Evergreen.V4.Domain.NewOti

        Evergreen.V3.Domain.Deliveries ->
            Evergreen.V4.Domain.Deliveries


processStatus : Evergreen.V3.Domain.ProcessStatus -> Evergreen.V4.Domain.ProcessStatus
processStatus old =
    case old of
        Evergreen.V3.Domain.ActiveProcess ->
            Evergreen.V4.Domain.ActiveProcess

        Evergreen.V3.Domain.CompletedProcess ->
            Evergreen.V4.Domain.CompletedProcess


rating : Evergreen.V3.Domain.Rating -> Evergreen.V4.Domain.Rating
rating old =
    case old of
        Evergreen.V3.Domain.One ->
            Evergreen.V4.Domain.One

        Evergreen.V3.Domain.Two ->
            Evergreen.V4.Domain.Two

        Evergreen.V3.Domain.Three ->
            Evergreen.V4.Domain.Three

        Evergreen.V3.Domain.Four ->
            Evergreen.V4.Domain.Four

        Evergreen.V3.Domain.Five ->
            Evergreen.V4.Domain.Five


review : Evergreen.V3.Domain.Review -> Evergreen.V4.Domain.Review
review old =
    case old of
        Evergreen.V3.Domain.Reviewed ->
            Evergreen.V4.Domain.Reviewed

        Evergreen.V3.Domain.NeedsReview p0 ->
            Evergreen.V4.Domain.NeedsReview (p0 |> user)


taskState : Evergreen.V3.Domain.TaskState -> Evergreen.V4.Domain.TaskState
taskState old =
    { applicability = old.applicability |> applicability
    , completions = old.completions |> List.map ownerState
    , evidence = old.evidence
    , notes = old.notes
    , applicabilityReview = old.applicabilityReview |> review
    }


user : Evergreen.V3.Domain.User -> Evergreen.V4.Domain.User
user old =
    case old of
        Evergreen.V3.Domain.UserOne ->
            Evergreen.V4.Domain.UserOne

        Evergreen.V3.Domain.UserTwo ->
            Evergreen.V4.Domain.UserTwo


session : Evergreen.V3.Types.Session -> Evergreen.V4.Types.Session
session old =
    { user = old.user |> user
    , keyHash = old.keyHash
    }


theme : Evergreen.V3.Types.Theme -> Evergreen.V4.Types.Theme
theme old =
    case old of
        Evergreen.V3.Types.SystemTheme ->
            Evergreen.V4.Types.SystemTheme

        Evergreen.V3.Types.LightTheme ->
            Evergreen.V4.Types.LightTheme

        Evergreen.V3.Types.DarkTheme ->
            Evergreen.V4.Types.DarkTheme


location : Evergreen.V3.Domain.Location -> Evergreen.V4.Domain.Location
location old =
    case old of
        Evergreen.V3.Domain.OnBoard ->
            Evergreen.V4.Domain.OnBoard

        Evergreen.V3.Domain.InBox ->
            Evergreen.V4.Domain.InBox
