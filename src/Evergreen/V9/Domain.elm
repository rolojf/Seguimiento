module Evergreen.V9.Domain exposing (..)

import Dict
import Evergreen.V9.WorkDate
import Evergreen.V9.WorkPlan


type User
    = UserOne
    | UserTwo


type Category
    = Ventex
    | Contractor
    | Personal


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


type Owner
    = Rolando
    | Dot
    | Others


type Modalidad
    = Simple (Maybe Evergreen.V9.WorkPlan.Link)
    | Trabajo Evergreen.V9.WorkPlan.Link (List Evergreen.V9.WorkPlan.Block)
    | Cita (Maybe Evergreen.V9.WorkPlan.Link) (List Evergreen.V9.WorkPlan.Block)
    | Separador


type PendingStatus
    = AwaitingApproval User
    | Approved
    | CompletedBy User Review
    | LegacyCompleted


type PendingOrigin
    = Standalone
    | ProcessTask String String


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


type alias ProcessFields =
    { client : String
    , templateId : String
    , startDate : String
    , context : String
    }


type ProcessStatus
    = ActiveProcess
    | CompletedProcess


type alias Process =
    { id : String
    , fields : ProcessFields
    , templateName : String
    , status : ProcessStatus
    , version : Int
    , createdAt : String
    , updatedAt : String
    }


type alias TemplateTask =
    { id : String
    , title : String
    , owner : Owner
    , requires : List String
    }


type alias ProcessTemplate =
    { id : String
    , name : String
    , tasks : List TemplateTask
    , version : Int
    , createdAt : String
    , updatedAt : String
    }


type ActivityRef
    = ActivityRef String


type alias Requirement =
    { dependent : ActivityRef
    , requirement : ActivityRef
    }


type alias DailySlot =
    { day : Evergreen.V9.WorkDate.Day
    , hour : Int
    }


type alias ActivityState =
    { requirements : List Requirement
    , workOrder : List String
    , dailySlots : Dict.Dict String DailySlot
    }


type alias Board =
    { opportunities : Dict.Dict String Opportunity
    , activities : Dict.Dict String Actividad
    , processes : Dict.Dict String Process
    , processTemplates : Dict.Dict String ProcessTemplate
    , nextId : Int
    , revision : Int
    , pendingOrderRevision : Int
    , schedule : Evergreen.V9.WorkPlan.Agenda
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


type Completion
    = Todo
    | Done


type CompletionEdit
    = KeepCompletion
    | ChangeCompletion Completion


type ActivityFilter
    = AllActivities
    | OpportunityFilter String
    | ProcessFilter String
    | UnlinkedPending


type ActivityTarget
    = PendingTarget Ref
    | WorkTarget Ref


type PendingContent
    = PendingTask String PendingStatus
    | Separator String


type alias PendingFields =
    { content : PendingContent
    , owner : Owner
    }


type alias PendingShift =
    { revision : Int
    , steps : Int
    }


type PendingMove
    = KeepPosition
    | ShiftPosition PendingShift


type alias ProcessTemplateFields =
    { name : String
    , tasks : List TemplateTask
    }


type alias Reservation =
    { workId : String
    , blockId : String
    , slot : Evergreen.V9.WorkPlan.Slot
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
    | WorkChange Evergreen.V9.WorkPlan.Command
    | SetPendingLink Ref (Maybe Evergreen.V9.WorkPlan.Link)
    | SaveLinkedPending Target PendingFields PendingMove CompletionEdit (Maybe Evergreen.V9.WorkPlan.Link)
    | SaveRelatedPending Target PendingFields PendingMove CompletionEdit OpportunityFields
    | SetRequirements Int ActivityTarget (List ActivityRef)
    | ConvertToWork Int Ref Evergreen.V9.WorkPlan.Link Int
    | ConvertToPending Int Ref
    | MoveWork Int Ref Int
    | ConfirmImpact Int Impact Change
    | AssignDailySlot Ref Evergreen.V9.WorkDate.Day Int
    | ClearDailySlot Ref
    | PurgeOldCompleted Owner
    | BoxWork Ref
    | ReactivateWork Ref
    | MovePendingToPosition Ref Int Int


type alias Archive =
    { checks : String
    , snapshots : String
    }
