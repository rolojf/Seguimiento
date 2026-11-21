module Evergreen.Migrate.V6 exposing (backendModel, backendMsg, frontendModel, frontendMsg, toBackend, toFrontend)

import Dict
import Evergreen.V5.Domain
import Evergreen.V5.Types
import Evergreen.V5.WorkDate
import Evergreen.V5.WorkPlan
import Evergreen.V6.Domain
import Evergreen.V6.Types
import Evergreen.V6.WorkDate
import Evergreen.V6.WorkPlan
import Lamdera.Migrations exposing (ModelMigration(..), MsgMigration(..))



-- V5 -> V6 preserves every existing backend field. No requirements or process
-- origins are inferred. Dict.keys matches the previous work listing order.


backendModel : Evergreen.V5.Types.BackendModel -> ModelMigration Evergreen.V6.Types.BackendModel Evergreen.V6.Types.BackendMsg
backendModel old =
    ModelMigrated ( migrate_Types_BackendModel old, Cmd.none )



-- Drop drafts and in-flight operations; they must be reviewed against V6 again.


frontendModel : Evergreen.V5.Types.FrontendModel -> ModelMigration Evergreen.V6.Types.FrontendModel Evergreen.V6.Types.FrontendMsg
frontendModel old =
    ModelMigrated
        ( { key = old.key
          , login = Evergreen.V6.Types.SignedOut { username = "", password = "", error = Just "La aplicación se actualizó. Vuelve a entrar." }
          , nextRequest = old.nextRequest + 1
          , theme = migrate_Types_Theme old.theme
          }
        , Cmd.none
        )


frontendMsg : Evergreen.V5.Types.FrontendMsg -> MsgMigration Evergreen.V6.Types.FrontendMsg Evergreen.V6.Types.FrontendMsg
frontendMsg _ =
    MsgOldValueIgnored


toBackend : Evergreen.V5.Types.ToBackend -> MsgMigration Evergreen.V6.Types.ToBackend Evergreen.V6.Types.BackendMsg
toBackend _ =
    MsgOldValueIgnored


backendMsg : Evergreen.V5.Types.BackendMsg -> MsgMigration Evergreen.V6.Types.BackendMsg Evergreen.V6.Types.BackendMsg
backendMsg _ =
    MsgOldValueIgnored


toFrontend : Evergreen.V5.Types.ToFrontend -> MsgMigration Evergreen.V6.Types.ToFrontend Evergreen.V6.Types.FrontendMsg
toFrontend _ =
    MsgOldValueIgnored


migrate_Types_BackendModel : Evergreen.V5.Types.BackendModel -> Evergreen.V6.Types.BackendModel
migrate_Types_BackendModel old =
    { board = old.board |> migrate_Domain_Board
    , archive = old.archive |> migrate_Domain_Archive
    , sessions = old.sessions |> Dict.map (\_ -> migrate_Types_Session)
    , clients = old.clients
    }


migrate_Domain_Board : Evergreen.V5.Domain.Board -> Evergreen.V6.Domain.Board
migrate_Domain_Board old =
    { opportunities = old.opportunities |> Dict.map (\_ -> migrate_Domain_Opportunity)
    , pending = old.pending |> Dict.map (\_ -> migrate_Domain_Pending)
    , processes = old.processes |> Dict.map (\_ -> migrate_Domain_Process)
    , nextId = old.nextId
    , revision = old.revision
    , pendingOrderRevision = old.pendingOrderRevision
    , workPlan = old.workPlan |> migrate_WorkPlan_Model
    , pendingLinks = old.pendingLinks |> Dict.map (\_ -> migrate_WorkPlan_Link)
    , activity = { requirements = [], workOrigins = Dict.empty, workOrder = Dict.keys old.workPlan.works }
    }


migrate_Domain_Opportunity : Evergreen.V5.Domain.Opportunity -> Evergreen.V6.Domain.Opportunity
migrate_Domain_Opportunity old =
    { id = old.id
    , fields = old.fields |> migrate_Domain_OpportunityFields
    , dx = old.dx
    , dy = old.dy
    , status = old.status |> migrate_Domain_OpportunityStatus
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    , review = old.review |> migrate_Domain_Review
    , location = old.location |> migrate_Domain_Location
    }


migrate_Domain_OpportunityFields : Evergreen.V5.Domain.OpportunityFields -> Evergreen.V6.Domain.OpportunityFields
migrate_Domain_OpportunityFields old =
    { title = old.title
    , category = old.category |> migrate_Domain_Category
    , kind = old.kind |> migrate_Domain_Kind
    , x = old.x |> migrate_Domain_Rating
    , y = old.y |> migrate_Domain_Rating
    , z = old.z |> migrate_Domain_Rating
    , notes = old.notes
    , source = old.source
    , proposed = old.proposed
    }


migrate_Domain_Category : Evergreen.V5.Domain.Category -> Evergreen.V6.Domain.Category
migrate_Domain_Category old =
    case old of
        Evergreen.V5.Domain.Ventex ->
            Evergreen.V6.Domain.Ventex

        Evergreen.V5.Domain.Contractor ->
            Evergreen.V6.Domain.Contractor


migrate_Domain_Kind : Evergreen.V5.Domain.Kind -> Evergreen.V6.Domain.Kind
migrate_Domain_Kind old =
    case old of
        Evergreen.V5.Domain.OpportunityKind ->
            Evergreen.V6.Domain.OpportunityKind

        Evergreen.V5.Domain.Responsibility ->
            Evergreen.V6.Domain.Responsibility


migrate_Domain_Rating : Evergreen.V5.Domain.Rating -> Evergreen.V6.Domain.Rating
migrate_Domain_Rating old =
    case old of
        Evergreen.V5.Domain.One ->
            Evergreen.V6.Domain.One

        Evergreen.V5.Domain.Two ->
            Evergreen.V6.Domain.Two

        Evergreen.V5.Domain.Three ->
            Evergreen.V6.Domain.Three

        Evergreen.V5.Domain.Four ->
            Evergreen.V6.Domain.Four

        Evergreen.V5.Domain.Five ->
            Evergreen.V6.Domain.Five


migrate_Domain_OpportunityStatus : Evergreen.V5.Domain.OpportunityStatus -> Evergreen.V6.Domain.OpportunityStatus
migrate_Domain_OpportunityStatus old =
    case old of
        Evergreen.V5.Domain.ActiveOpportunity p0 ->
            Evergreen.V6.Domain.ActiveOpportunity (p0 |> migrate_Domain_CompletionProposal)

        Evergreen.V5.Domain.DiscardedOpportunity ->
            Evergreen.V6.Domain.DiscardedOpportunity

        Evergreen.V5.Domain.CompletedOpportunity ->
            Evergreen.V6.Domain.CompletedOpportunity


migrate_Domain_CompletionProposal : Evergreen.V5.Domain.CompletionProposal -> Evergreen.V6.Domain.CompletionProposal
migrate_Domain_CompletionProposal old =
    case old of
        Evergreen.V5.Domain.NoCompletionProposal ->
            Evergreen.V6.Domain.NoCompletionProposal

        Evergreen.V5.Domain.CompletionProposed ->
            Evergreen.V6.Domain.CompletionProposed


migrate_Domain_Review : Evergreen.V5.Domain.Review -> Evergreen.V6.Domain.Review
migrate_Domain_Review old =
    case old of
        Evergreen.V5.Domain.Reviewed ->
            Evergreen.V6.Domain.Reviewed

        Evergreen.V5.Domain.NeedsReview p0 ->
            Evergreen.V6.Domain.NeedsReview (p0 |> migrate_Domain_User)


migrate_Domain_User : Evergreen.V5.Domain.User -> Evergreen.V6.Domain.User
migrate_Domain_User old =
    case old of
        Evergreen.V5.Domain.UserOne ->
            Evergreen.V6.Domain.UserOne

        Evergreen.V5.Domain.UserTwo ->
            Evergreen.V6.Domain.UserTwo


migrate_Domain_Location : Evergreen.V5.Domain.Location -> Evergreen.V6.Domain.Location
migrate_Domain_Location old =
    case old of
        Evergreen.V5.Domain.OnBoard ->
            Evergreen.V6.Domain.OnBoard

        Evergreen.V5.Domain.InBox ->
            Evergreen.V6.Domain.InBox


migrate_Domain_Pending : Evergreen.V5.Domain.Pending -> Evergreen.V6.Domain.Pending
migrate_Domain_Pending old =
    { id = old.id
    , fields = old.fields |> migrate_Domain_PendingFields
    , deleted = old.deleted
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    , position = old.position
    , origin = old.origin |> migrate_Domain_PendingOrigin
    , location = old.location |> migrate_Domain_Location
    }


migrate_Domain_PendingFields : Evergreen.V5.Domain.PendingFields -> Evergreen.V6.Domain.PendingFields
migrate_Domain_PendingFields old =
    { content = old.content |> migrate_Domain_PendingContent
    , owner = old.owner |> migrate_Domain_Owner
    }


migrate_Domain_PendingContent : Evergreen.V5.Domain.PendingContent -> Evergreen.V6.Domain.PendingContent
migrate_Domain_PendingContent old =
    case old of
        Evergreen.V5.Domain.PendingTask p0 p1 ->
            Evergreen.V6.Domain.PendingTask p0 (p1 |> migrate_Domain_PendingStatus)

        Evergreen.V5.Domain.Separator p0 ->
            Evergreen.V6.Domain.Separator p0


migrate_Domain_PendingStatus : Evergreen.V5.Domain.PendingStatus -> Evergreen.V6.Domain.PendingStatus
migrate_Domain_PendingStatus old =
    case old of
        Evergreen.V5.Domain.AwaitingApproval p0 ->
            Evergreen.V6.Domain.AwaitingApproval (p0 |> migrate_Domain_User)

        Evergreen.V5.Domain.Approved ->
            Evergreen.V6.Domain.Approved

        Evergreen.V5.Domain.CompletedBy p0 p1 ->
            Evergreen.V6.Domain.CompletedBy (p0 |> migrate_Domain_User)
                (p1 |> migrate_Domain_Review)

        Evergreen.V5.Domain.LegacyCompleted ->
            Evergreen.V6.Domain.LegacyCompleted


migrate_Domain_Owner : Evergreen.V5.Domain.Owner -> Evergreen.V6.Domain.Owner
migrate_Domain_Owner old =
    case old of
        Evergreen.V5.Domain.Rolando ->
            Evergreen.V6.Domain.Rolando

        Evergreen.V5.Domain.Dot ->
            Evergreen.V6.Domain.Dot

        Evergreen.V5.Domain.Others ->
            Evergreen.V6.Domain.Others


migrate_Domain_PendingOrigin : Evergreen.V5.Domain.PendingOrigin -> Evergreen.V6.Domain.PendingOrigin
migrate_Domain_PendingOrigin old =
    case old of
        Evergreen.V5.Domain.Standalone ->
            Evergreen.V6.Domain.Standalone

        Evergreen.V5.Domain.ProcessTask p0 p1 ->
            Evergreen.V6.Domain.ProcessTask p0 p1


migrate_Domain_Process : Evergreen.V5.Domain.Process -> Evergreen.V6.Domain.Process
migrate_Domain_Process old =
    { id = old.id
    , fields = old.fields |> migrate_Domain_ProcessFields
    , status = old.status |> migrate_Domain_ProcessStatus
    , states = old.states |> Dict.map (\_ -> migrate_Domain_TaskState)
    , closure = old.closure |> migrate_Domain_Closure
    , legacySummary = old.legacySummary
    , templateVersion = old.templateVersion
    , version = old.version
    , createdAt = old.createdAt
    , updatedAt = old.updatedAt
    }


migrate_Domain_ProcessFields : Evergreen.V5.Domain.ProcessFields -> Evergreen.V6.Domain.ProcessFields
migrate_Domain_ProcessFields old =
    { client = old.client
    , kind = old.kind |> migrate_Domain_ProcessKind
    , startDate = old.startDate
    , context = old.context
    }


migrate_Domain_ProcessKind : Evergreen.V5.Domain.ProcessKind -> Evergreen.V6.Domain.ProcessKind
migrate_Domain_ProcessKind old =
    case old of
        Evergreen.V5.Domain.NewOti ->
            Evergreen.V6.Domain.NewOti

        Evergreen.V5.Domain.Deliveries ->
            Evergreen.V6.Domain.Deliveries


migrate_Domain_ProcessStatus : Evergreen.V5.Domain.ProcessStatus -> Evergreen.V6.Domain.ProcessStatus
migrate_Domain_ProcessStatus old =
    case old of
        Evergreen.V5.Domain.ActiveProcess ->
            Evergreen.V6.Domain.ActiveProcess

        Evergreen.V5.Domain.CompletedProcess ->
            Evergreen.V6.Domain.CompletedProcess


migrate_Domain_TaskState : Evergreen.V5.Domain.TaskState -> Evergreen.V6.Domain.TaskState
migrate_Domain_TaskState old =
    { applicability = old.applicability |> migrate_Domain_Applicability
    , completions = old.completions |> List.map migrate_Domain_OwnerState
    , evidence = old.evidence
    , notes = old.notes
    , applicabilityReview = old.applicabilityReview |> migrate_Domain_Review
    }


migrate_Domain_Applicability : Evergreen.V5.Domain.Applicability -> Evergreen.V6.Domain.Applicability
migrate_Domain_Applicability old =
    case old of
        Evergreen.V5.Domain.Applicable ->
            Evergreen.V6.Domain.Applicable

        Evergreen.V5.Domain.NotApplicable ->
            Evergreen.V6.Domain.NotApplicable


migrate_Domain_OwnerState : Evergreen.V5.Domain.OwnerState -> Evergreen.V6.Domain.OwnerState
migrate_Domain_OwnerState old =
    { owner = old.owner |> migrate_Domain_Owner
    , completion = old.completion |> migrate_Domain_Completion
    , review = old.review |> migrate_Domain_Review
    }


migrate_Domain_Completion : Evergreen.V5.Domain.Completion -> Evergreen.V6.Domain.Completion
migrate_Domain_Completion old =
    case old of
        Evergreen.V5.Domain.Todo ->
            Evergreen.V6.Domain.Todo

        Evergreen.V5.Domain.Done ->
            Evergreen.V6.Domain.Done


migrate_Domain_Closure : Evergreen.V5.Domain.Closure -> Evergreen.V6.Domain.Closure
migrate_Domain_Closure old =
    case old of
        Evergreen.V5.Domain.Open ->
            Evergreen.V6.Domain.Open

        Evergreen.V5.Domain.PersonallyClosed p0 ->
            Evergreen.V6.Domain.PersonallyClosed p0


migrate_WorkPlan_Model : Evergreen.V5.WorkPlan.Model -> Evergreen.V6.WorkPlan.Model
migrate_WorkPlan_Model old =
    { works = old.works |> Dict.map (\_ -> migrate_WorkPlan_Work)
    , unavailable = old.unavailable
    , lunch = old.lunch
    , proposals = old.proposals |> Dict.map (\_ -> migrate_WorkPlan_Proposal)
    , nextId = old.nextId
    }


migrate_WorkPlan_Work : Evergreen.V5.WorkPlan.Work -> Evergreen.V6.WorkPlan.Work
migrate_WorkPlan_Work old =
    { id = old.id
    , title = old.title
    , link = old.link |> migrate_WorkPlan_Link
    , status = old.status |> migrate_WorkPlan_Status
    , blocks = old.blocks |> List.map migrate_WorkPlan_Block
    , version = old.version
    }


migrate_WorkPlan_Link : Evergreen.V5.WorkPlan.Link -> Evergreen.V6.WorkPlan.Link
migrate_WorkPlan_Link old =
    case old of
        Evergreen.V5.WorkPlan.OpportunityLink p0 ->
            Evergreen.V6.WorkPlan.OpportunityLink p0

        Evergreen.V5.WorkPlan.ProcessLink p0 ->
            Evergreen.V6.WorkPlan.ProcessLink p0


migrate_WorkPlan_Status : Evergreen.V5.WorkPlan.Status -> Evergreen.V6.WorkPlan.Status
migrate_WorkPlan_Status old =
    case old of
        Evergreen.V5.WorkPlan.Open ->
            Evergreen.V6.WorkPlan.Open

        Evergreen.V5.WorkPlan.Finished ->
            Evergreen.V6.WorkPlan.Finished

        Evergreen.V5.WorkPlan.Deleted ->
            Evergreen.V6.WorkPlan.Deleted


migrate_WorkPlan_Block : Evergreen.V5.WorkPlan.Block -> Evergreen.V6.WorkPlan.Block
migrate_WorkPlan_Block old =
    { id = old.id
    , state = old.state |> migrate_WorkPlan_BlockState
    }


migrate_WorkPlan_BlockState : Evergreen.V5.WorkPlan.BlockState -> Evergreen.V6.WorkPlan.BlockState
migrate_WorkPlan_BlockState old =
    case old of
        Evergreen.V5.WorkPlan.Unscheduled ->
            Evergreen.V6.WorkPlan.Unscheduled

        Evergreen.V5.WorkPlan.Scheduled p0 ->
            Evergreen.V6.WorkPlan.Scheduled (p0 |> migrate_WorkPlan_Slot)

        Evergreen.V5.WorkPlan.Realized p0 p1 ->
            Evergreen.V6.WorkPlan.Realized (p0 |> migrate_WorkPlan_Slot)
                (p1 |> migrate_WorkPlan_Snapshot)


migrate_WorkPlan_Slot : Evergreen.V5.WorkPlan.Slot -> Evergreen.V6.WorkPlan.Slot
migrate_WorkPlan_Slot old =
    { day = old.day |> migrate_WorkDate_Day
    , index = old.index
    }


migrate_WorkDate_Day : Evergreen.V5.WorkDate.Day -> Evergreen.V6.WorkDate.Day
migrate_WorkDate_Day old =
    case old of
        Evergreen.V5.WorkDate.Day p0 ->
            Evergreen.V6.WorkDate.Day p0


migrate_WorkPlan_Snapshot : Evergreen.V5.WorkPlan.Snapshot -> Evergreen.V6.WorkPlan.Snapshot
migrate_WorkPlan_Snapshot old =
    { link = old.link |> migrate_WorkPlan_Link
    , title = old.title
    , color = old.color |> migrate_WorkPlan_Color
    }


migrate_WorkPlan_Color : Evergreen.V5.WorkPlan.Color -> Evergreen.V6.WorkPlan.Color
migrate_WorkPlan_Color old =
    case old of
        Evergreen.V5.WorkPlan.VentexOpportunity ->
            Evergreen.V6.WorkPlan.VentexOpportunity

        Evergreen.V5.WorkPlan.VentexResponsibility ->
            Evergreen.V6.WorkPlan.VentexResponsibility

        Evergreen.V5.WorkPlan.ContractorOpportunity ->
            Evergreen.V6.WorkPlan.ContractorOpportunity

        Evergreen.V5.WorkPlan.ContractorResponsibility ->
            Evergreen.V6.WorkPlan.ContractorResponsibility

        Evergreen.V5.WorkPlan.ProcessColor ->
            Evergreen.V6.WorkPlan.ProcessColor


migrate_WorkPlan_Proposal : Evergreen.V5.WorkPlan.Proposal -> Evergreen.V6.WorkPlan.Proposal
migrate_WorkPlan_Proposal old =
    { id = old.id
    , revision = old.revision
    , edits = old.edits |> List.map migrate_WorkPlan_Edit
    , nextId = old.nextId
    }


migrate_WorkPlan_Edit : Evergreen.V5.WorkPlan.Edit -> Evergreen.V6.WorkPlan.Edit
migrate_WorkPlan_Edit old =
    case old of
        Evergreen.V5.WorkPlan.Create p0 ->
            Evergreen.V6.WorkPlan.Create (p0 |> migrate_WorkPlan_Fields)

        Evergreen.V5.WorkPlan.CreateAt p0 p1 ->
            Evergreen.V6.WorkPlan.CreateAt (p0 |> migrate_WorkPlan_Fields)
                (p1 |> migrate_WorkPlan_Slot)

        Evergreen.V5.WorkPlan.Update p0 p1 p2 ->
            Evergreen.V6.WorkPlan.Update (p0 |> migrate_WorkPlan_Ref)
                p1
                (p2 |> migrate_WorkPlan_Link)

        Evergreen.V5.WorkPlan.Schedule p0 p1 ->
            Evergreen.V6.WorkPlan.Schedule (p0 |> migrate_WorkPlan_Ref)
                (p1 |> migrate_WorkPlan_Slot)

        Evergreen.V5.WorkPlan.Move p0 p1 p2 ->
            Evergreen.V6.WorkPlan.Move (p0 |> migrate_WorkPlan_Ref)
                p1
                (p2 |> migrate_WorkPlan_Slot)

        Evergreen.V5.WorkPlan.MoveToDate p0 p1 p2 ->
            Evergreen.V6.WorkPlan.MoveToDate (p0 |> migrate_WorkPlan_Ref)
                p1
                (p2 |> migrate_WorkDate_Day)

        Evergreen.V5.WorkPlan.Unschedule p0 p1 ->
            Evergreen.V6.WorkPlan.Unschedule (p0 |> migrate_WorkPlan_Ref) p1

        Evergreen.V5.WorkPlan.Delete p0 ->
            Evergreen.V6.WorkPlan.Delete (p0 |> migrate_WorkPlan_Ref)


migrate_WorkPlan_Fields : Evergreen.V5.WorkPlan.Fields -> Evergreen.V6.WorkPlan.Fields
migrate_WorkPlan_Fields old =
    { title = old.title
    , link = old.link |> migrate_WorkPlan_Link
    , count = old.count
    }


migrate_WorkPlan_Ref : Evergreen.V5.WorkPlan.Ref -> Evergreen.V6.WorkPlan.Ref
migrate_WorkPlan_Ref old =
    old


migrate_Domain_Archive : Evergreen.V5.Domain.Archive -> Evergreen.V6.Domain.Archive
migrate_Domain_Archive old =
    old


migrate_Types_Session : Evergreen.V5.Types.Session -> Evergreen.V6.Types.Session
migrate_Types_Session old =
    { user = old.user |> migrate_Domain_User
    , keyHash = old.keyHash
    }


migrate_Types_Theme : Evergreen.V5.Types.Theme -> Evergreen.V6.Types.Theme
migrate_Types_Theme old =
    case old of
        Evergreen.V5.Types.SystemTheme ->
            Evergreen.V6.Types.SystemTheme

        Evergreen.V5.Types.LightTheme ->
            Evergreen.V6.Types.LightTheme

        Evergreen.V5.Types.DarkTheme ->
            Evergreen.V6.Types.DarkTheme
