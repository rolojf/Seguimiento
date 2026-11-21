module Evergreen.V6.Domain exposing (..)

import Dict
import Evergreen.V6.WorkPlan


type User
    = UserOne
    | UserTwo


type Category
    = Ventex
    | Contractor


type Kind
    = OpportunityKind
    | Responsibility


type Rating
    = One
    | Two
    | Three
    | Four
    | Five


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


type Review
    = Reviewed
    | NeedsReview User


type Location
    = OnBoard
    | InBox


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


type Owner
    = Rolando
    | Dot
    | Others


type alias PendingFields =
    { content : PendingContent
    , owner : Owner
    }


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


type ProcessKind
    = NewOti
    | Deliveries


type alias ProcessFields =
    { client : String
    , kind : ProcessKind
    , startDate : String
    , context : String
    }


type ProcessStatus
    = ActiveProcess
    | CompletedProcess


type Applicability
    = Applicable
    | NotApplicable


type Completion
    = Todo
    | Done


type alias OwnerState =
    { owner : Owner
    , completion : Completion
    , review : Review
    }


type alias TaskState =
    { applicability : Applicability
    , completions : List OwnerState
    , evidence : Maybe String
    , notes : String
    , applicabilityReview : Review
    }


type Closure
    = Open
    | PersonallyClosed String


type alias Process =
    { id : String
    , fields : ProcessFields
    , status : ProcessStatus
    , states : Dict.Dict String TaskState
    , closure : Closure
    , legacySummary : String
    , templateVersion : Int
    , version : Int
    , createdAt : String
    , updatedAt : String
    }


type ActivityRef
    = PendingRef String
    | WorkRef String


type alias Requirement =
    { dependent : ActivityRef
    , requirement : ActivityRef
    }


type alias ActivityState =
    { requirements : List Requirement
    , workOrigins : Dict.Dict String PendingOrigin
    , workOrder : List String
    }


type alias Board =
    { opportunities : Dict.Dict String Opportunity
    , pending : Dict.Dict String Pending
    , processes : Dict.Dict String Process
    , nextId : Int
    , revision : Int
    , pendingOrderRevision : Int
    , workPlan : Evergreen.V6.WorkPlan.Model
    , pendingLinks : Dict.Dict String Evergreen.V6.WorkPlan.Link
    , activity : ActivityState
    }


type alias Ref =
    { id : String
    , version : Int
    }


type Target
    = New
    | Existing Ref


type alias Placement =
    { x : Rating
    , y : Rating
    , dx : Float
    , dy : Float
    }


type CompletionEdit
    = KeepCompletion
    | ChangeCompletion Completion


type ActivityFilter
    = AllActivities
    | OpportunityFilter String
    | UnlinkedPending


type ActivityTarget
    = PendingTarget Ref
    | WorkTarget Ref


type alias PendingShift =
    { revision : Int
    , steps : Int
    }


type PendingMove
    = KeepPosition
    | ShiftPosition PendingShift


type Checkbox
    = ApplicabilityBox
    | CompletionBox Owner


type TaskChange
    = SetCompletion Owner Completion
    | ExcludeTask
    | RestoreTask
    | Acknowledge Checkbox


type alias Reservation =
    { workId : String
    , blockId : String
    , slot : Evergreen.V6.WorkPlan.Slot
    }


type alias Impact =
    { releases : List Reservation
    , removed : List Requirement
    }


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
    | PurgeSeparator Ref
    | CreateProcess ProcessFields
    | SendToPending Ref String
    | WithdrawPending Ref String
    | ChangeTask Ref String TaskChange
    | CompleteProcess Ref
    | PurgeProcess Ref
    | SaveTaskNotes Ref String String
    | BoxOpportunity Ref
    | BoxPending Ref
    | ReactivateOpportunity Ref
    | ReactivatePending Ref
    | ReactivateAll Int
    | ReactivatePendingBox Int
    | ReactivateOpportunityBox Int
    | WorkChange Evergreen.V6.WorkPlan.Command
    | SetPendingLink Ref (Maybe Evergreen.V6.WorkPlan.Link)
    | SaveLinkedPending Target PendingFields PendingMove CompletionEdit (Maybe Evergreen.V6.WorkPlan.Link)
    | SaveRelatedPending Target PendingFields PendingMove CompletionEdit OpportunityFields
    | SetRequirements Int ActivityTarget (List ActivityRef)
    | ConvertToWork Int Ref Evergreen.V6.WorkPlan.Fields
    | ConvertToPending Int Ref
    | MoveWork Int Ref Int
    | ConfirmImpact Int Impact Change


type alias Archive =
    { checks : String
    , snapshots : String
    }
