module Evergreen.V9.Dashboard exposing (..)

import Evergreen.V9.ActivityUi
import Evergreen.V9.DeepWork
import Evergreen.V9.Domain
import Evergreen.V9.Opportunities
import Evergreen.V9.Pending
import Evergreen.V9.Processes
import Evergreen.V9.WorkDate
import Evergreen.V9.WorkPlan


type ActiveTarget
    = ActiveMap
    | ActiveProcess
    | ActivePending
    | ActiveWork


type alias Toast =
    { result : Result String String
    , ticks : Int
    }


type Section
    = MapSection
    | ProcessSection
    | WorkSection


type KeyPrefix
    = NoPrefix
    | CtrlCPrefix


type CrossDrag
    = NoCrossDrag
    | DragPending Evergreen.V9.Domain.Ref (Maybe Evergreen.V9.WorkPlan.Link)
    | DragWork Evergreen.V9.Domain.Ref Bool


type alias Model =
    { opportunities : Evergreen.V9.Opportunities.Model
    , processes : Evergreen.V9.Processes.Model
    , pending : Evergreen.V9.Pending.Model
    , active : Maybe ActiveTarget
    , message : Maybe (Result String String)
    , pendingAction : Maybe String
    , toast : Maybe Toast
    , openSection : Maybe Section
    , deepWork : Evergreen.V9.DeepWork.Model
    , opportunityFilter : Evergreen.V9.Domain.ActivityFilter
    , activity : Evergreen.V9.ActivityUi.Model
    , focusedSection : Section
    , focusedItem : Maybe String
    , keyPrefix : KeyPrefix
    , crossDrag : CrossDrag
    , pendingJump : Maybe ( Int, String )
    , jumpSeq : Int
    }


type alias KeyEvent =
    { key : String
    , ctrl : Bool
    , alt : Bool
    , meta : Bool
    , shift : Bool
    , repeat : Bool
    , inField : Bool
    , inInteractive : Bool
    }


type Msg
    = OpportunityMsg Evergreen.V9.Opportunities.Msg
    | ProcessMsg Evergreen.V9.Processes.Msg
    | PendingMsg Evergreen.V9.Pending.Msg
    | WorkMsg Evergreen.V9.DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
    | UnlinkedFilter
    | ActivityMsg Evergreen.V9.ActivityUi.Msg
    | KeyDown KeyEvent
    | FocusedDom
    | ToastTick
    | DismissToast
    | DragPendingStart Evergreen.V9.Domain.Ref (Maybe Evergreen.V9.WorkPlan.Link)
    | DragPendingFromTodayStart Evergreen.V9.Domain.Ref (Maybe Evergreen.V9.WorkPlan.Link)
    | DragWorkStart Evergreen.V9.Domain.Ref Bool
    | DragEnd
    | DropPendingToUnscheduled
    | DropPendingToTodayHour Evergreen.V9.WorkDate.Day Int
    | DropWorkToPending
    | ToggleTodayPending Evergreen.V9.Domain.Ref
    | ClearTodayPending Evergreen.V9.Domain.Ref
    | ReactivateWorkFromBox Evergreen.V9.Domain.Ref
    | CommitOpportunityJump Int String
