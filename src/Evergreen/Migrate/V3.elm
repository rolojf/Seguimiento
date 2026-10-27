module Evergreen.Migrate.V3 exposing (backendModel, backendMsg, frontendModel, frontendMsg, toBackend, toFrontend)

import Dict
import Evergreen.V2.Domain
import Evergreen.V2.Types
import Evergreen.V3.Domain
import Evergreen.V3.Types
import Lamdera.Migrations exposing (ModelMigration(..), MsgMigration(..))



-- Copy every persisted field; Box only adds OnBoard to existing records.


backendModel : Evergreen.V2.Types.BackendModel -> ModelMigration Evergreen.V3.Types.BackendModel Evergreen.V3.Types.BackendMsg
backendModel old =
    ModelMigrated ( backend old, Cmd.none )



-- Old drags mean closeness on Y. Reopen the UI rather than replay V2 actions
-- against the new potential axis or leave a completion timer running across versions.
-- The backend retains sessions, all board states and the complete archive.


frontendModel : Evergreen.V2.Types.FrontendModel -> ModelMigration Evergreen.V3.Types.FrontendModel Evergreen.V3.Types.FrontendMsg
frontendModel old =
    ModelMigrated
        ( { key = old.key
          , login = Evergreen.V3.Types.SignedOut { username = "", password = "", error = Just "La aplicación se actualizó. Vuelve a entrar." }
          , nextRequest = old.nextRequest + 1
          , theme = theme old.theme
          }
        , Cmd.none
        )


backendMsg : Evergreen.V2.Types.BackendMsg -> MsgMigration Evergreen.V3.Types.BackendMsg Evergreen.V3.Types.BackendMsg
backendMsg _ =
    MsgOldValueIgnored


frontendMsg : Evergreen.V2.Types.FrontendMsg -> MsgMigration Evergreen.V3.Types.FrontendMsg Evergreen.V3.Types.FrontendMsg
frontendMsg _ =
    MsgOldValueIgnored


toBackend : Evergreen.V2.Types.ToBackend -> MsgMigration Evergreen.V3.Types.ToBackend Evergreen.V3.Types.BackendMsg
toBackend _ =
    MsgOldValueIgnored


toFrontend : Evergreen.V2.Types.ToFrontend -> MsgMigration Evergreen.V3.Types.ToFrontend Evergreen.V3.Types.FrontendMsg
toFrontend _ =
    MsgOldValueIgnored


backend : Evergreen.V2.Types.BackendModel -> Evergreen.V3.Types.BackendModel
backend old =
    { board = old.board |> board
    , archive = old.archive |> archive
    , sessions = old.sessions |> Dict.map (\_ -> session)
    , clients = old.clients
    }


applicability : Evergreen.V2.Domain.Applicability -> Evergreen.V3.Domain.Applicability
applicability old =
    case old of
        Evergreen.V2.Domain.Applicable ->
            Evergreen.V3.Domain.Applicable

        Evergreen.V2.Domain.NotApplicable ->
            Evergreen.V3.Domain.NotApplicable


archive : Evergreen.V2.Domain.Archive -> Evergreen.V3.Domain.Archive
archive old =
    old


board : Evergreen.V2.Domain.Board -> Evergreen.V3.Domain.Board
board old =
    { opportunities = old.opportunities |> Dict.map (\_ -> opportunity)
    , pending = old.pending |> Dict.map (\_ -> pending)
    , processes = old.processes |> Dict.map (\_ -> process)
    , nextId = old.nextId
    , revision = old.revision
    , pendingOrderRevision = old.pendingOrderRevision
    }


category : Evergreen.V2.Domain.Category -> Evergreen.V3.Domain.Category
category old =
    case old of
        Evergreen.V2.Domain.Ventex ->
            Evergreen.V3.Domain.Ventex

        Evergreen.V2.Domain.Contractor ->
            Evergreen.V3.Domain.Contractor


closure : Evergreen.V2.Domain.Closure -> Evergreen.V3.Domain.Closure
closure old =
    case old of
        Evergreen.V2.Domain.Open ->
            Evergreen.V3.Domain.Open

        Evergreen.V2.Domain.PersonallyClosed p0 ->
            Evergreen.V3.Domain.PersonallyClosed p0


completion : Evergreen.V2.Domain.Completion -> Evergreen.V3.Domain.Completion
completion old =
    case old of
        Evergreen.V2.Domain.Todo ->
            Evergreen.V3.Domain.Todo

        Evergreen.V2.Domain.Done ->
            Evergreen.V3.Domain.Done


completionProposal : Evergreen.V2.Domain.CompletionProposal -> Evergreen.V3.Domain.CompletionProposal
completionProposal old =
    case old of
        Evergreen.V2.Domain.NoCompletionProposal ->
            Evergreen.V3.Domain.NoCompletionProposal

        Evergreen.V2.Domain.CompletionProposed ->
            Evergreen.V3.Domain.CompletionProposed


kind : Evergreen.V2.Domain.Kind -> Evergreen.V3.Domain.Kind
kind old =
    case old of
        Evergreen.V2.Domain.OpportunityKind ->
            Evergreen.V3.Domain.OpportunityKind

        Evergreen.V2.Domain.Responsibility ->
            Evergreen.V3.Domain.Responsibility


opportunity : Evergreen.V2.Domain.Opportunity -> Evergreen.V3.Domain.Opportunity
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
    , location = Evergreen.V3.Domain.OnBoard
    }


opportunityFields : Evergreen.V2.Domain.OpportunityFields -> Evergreen.V3.Domain.OpportunityFields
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


opportunityStatus : Evergreen.V2.Domain.OpportunityStatus -> Evergreen.V3.Domain.OpportunityStatus
opportunityStatus old =
    case old of
        Evergreen.V2.Domain.ActiveOpportunity p0 ->
            Evergreen.V3.Domain.ActiveOpportunity (p0 |> completionProposal)

        Evergreen.V2.Domain.DiscardedOpportunity ->
            Evergreen.V3.Domain.DiscardedOpportunity

        Evergreen.V2.Domain.CompletedOpportunity ->
            Evergreen.V3.Domain.CompletedOpportunity


owner : Evergreen.V2.Domain.Owner -> Evergreen.V3.Domain.Owner
owner old =
    case old of
        Evergreen.V2.Domain.Rolando ->
            Evergreen.V3.Domain.Rolando

        Evergreen.V2.Domain.Dot ->
            Evergreen.V3.Domain.Dot

        Evergreen.V2.Domain.Others ->
            Evergreen.V3.Domain.Others


ownerState : Evergreen.V2.Domain.OwnerState -> Evergreen.V3.Domain.OwnerState
ownerState old =
    { owner = old.owner |> owner
    , completion = old.completion |> completion
    , review = old.review |> review
    }


pending : Evergreen.V2.Domain.Pending -> Evergreen.V3.Domain.Pending
pending old =
    { id = old.id
    , fields = old.fields |> pendingFields
    , deleted = old.deleted
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    , position = old.position
    , origin = old.origin |> pendingOrigin
    , location = Evergreen.V3.Domain.OnBoard
    }


pendingContent : Evergreen.V2.Domain.PendingContent -> Evergreen.V3.Domain.PendingContent
pendingContent old =
    case old of
        Evergreen.V2.Domain.PendingTask p0 p1 ->
            Evergreen.V3.Domain.PendingTask p0 (p1 |> pendingStatus)

        Evergreen.V2.Domain.Separator p0 ->
            Evergreen.V3.Domain.Separator p0


pendingFields : Evergreen.V2.Domain.PendingFields -> Evergreen.V3.Domain.PendingFields
pendingFields old =
    { content = old.content |> pendingContent
    , owner = old.owner |> owner
    }


pendingOrigin : Evergreen.V2.Domain.PendingOrigin -> Evergreen.V3.Domain.PendingOrigin
pendingOrigin old =
    case old of
        Evergreen.V2.Domain.Standalone ->
            Evergreen.V3.Domain.Standalone

        Evergreen.V2.Domain.ProcessTask p0 p1 ->
            Evergreen.V3.Domain.ProcessTask p0 p1


pendingStatus : Evergreen.V2.Domain.PendingStatus -> Evergreen.V3.Domain.PendingStatus
pendingStatus old =
    case old of
        Evergreen.V2.Domain.AwaitingApproval p0 ->
            Evergreen.V3.Domain.AwaitingApproval (p0 |> user)

        Evergreen.V2.Domain.Approved ->
            Evergreen.V3.Domain.Approved

        Evergreen.V2.Domain.CompletedBy p0 p1 ->
            Evergreen.V3.Domain.CompletedBy (p0 |> user)
                (p1 |> review)

        Evergreen.V2.Domain.LegacyCompleted ->
            Evergreen.V3.Domain.LegacyCompleted


process : Evergreen.V2.Domain.Process -> Evergreen.V3.Domain.Process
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


processFields : Evergreen.V2.Domain.ProcessFields -> Evergreen.V3.Domain.ProcessFields
processFields old =
    { client = old.client
    , kind = old.kind |> processKind
    , startDate = old.startDate
    , context = old.context
    }


processKind : Evergreen.V2.Domain.ProcessKind -> Evergreen.V3.Domain.ProcessKind
processKind old =
    case old of
        Evergreen.V2.Domain.NewOti ->
            Evergreen.V3.Domain.NewOti

        Evergreen.V2.Domain.Deliveries ->
            Evergreen.V3.Domain.Deliveries


processStatus : Evergreen.V2.Domain.ProcessStatus -> Evergreen.V3.Domain.ProcessStatus
processStatus old =
    case old of
        Evergreen.V2.Domain.ActiveProcess ->
            Evergreen.V3.Domain.ActiveProcess

        Evergreen.V2.Domain.CompletedProcess ->
            Evergreen.V3.Domain.CompletedProcess


rating : Evergreen.V2.Domain.Rating -> Evergreen.V3.Domain.Rating
rating old =
    case old of
        Evergreen.V2.Domain.One ->
            Evergreen.V3.Domain.One

        Evergreen.V2.Domain.Two ->
            Evergreen.V3.Domain.Two

        Evergreen.V2.Domain.Three ->
            Evergreen.V3.Domain.Three

        Evergreen.V2.Domain.Four ->
            Evergreen.V3.Domain.Four

        Evergreen.V2.Domain.Five ->
            Evergreen.V3.Domain.Five


review : Evergreen.V2.Domain.Review -> Evergreen.V3.Domain.Review
review old =
    case old of
        Evergreen.V2.Domain.Reviewed ->
            Evergreen.V3.Domain.Reviewed

        Evergreen.V2.Domain.NeedsReview p0 ->
            Evergreen.V3.Domain.NeedsReview (p0 |> user)


taskState : Evergreen.V2.Domain.TaskState -> Evergreen.V3.Domain.TaskState
taskState old =
    { applicability = old.applicability |> applicability
    , completions = old.completions |> List.map ownerState
    , evidence = old.evidence
    , notes = old.notes
    , applicabilityReview = old.applicabilityReview |> review
    }


user : Evergreen.V2.Domain.User -> Evergreen.V3.Domain.User
user old =
    case old of
        Evergreen.V2.Domain.UserOne ->
            Evergreen.V3.Domain.UserOne

        Evergreen.V2.Domain.UserTwo ->
            Evergreen.V3.Domain.UserTwo


session : Evergreen.V2.Types.Session -> Evergreen.V3.Types.Session
session old =
    { user = old.user |> user
    , keyHash = old.keyHash
    }


theme : Evergreen.V2.Types.Theme -> Evergreen.V3.Types.Theme
theme old =
    case old of
        Evergreen.V2.Types.SystemTheme ->
            Evergreen.V3.Types.SystemTheme

        Evergreen.V2.Types.LightTheme ->
            Evergreen.V3.Types.LightTheme

        Evergreen.V2.Types.DarkTheme ->
            Evergreen.V3.Types.DarkTheme
