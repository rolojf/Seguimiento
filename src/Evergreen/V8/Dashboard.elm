module Evergreen.V8.Dashboard exposing (..)

import Evergreen.V8.ActivityUi
import Evergreen.V8.DeepWork
import Evergreen.V8.Domain
import Evergreen.V8.Opportunities
import Evergreen.V8.Pending
import Evergreen.V8.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | WorkSection


type alias Toast =
    { result : Result String String
    , ticks : Int
    }


type PendingColumn
    = LeftCol
    | MiddleCol
    | RightCol


type KeyPrefix
    = NoPrefix
    | CtrlCPrefix


type alias Model =
    { opportunities : Evergreen.V8.Opportunities.Model
    , processes : Evergreen.V8.Processes.Model
    , pending : Evergreen.V8.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , pendingAction : Maybe String
    , toast : Maybe Toast
    , openSection : Maybe Section
    , deepWork : Evergreen.V8.DeepWork.Model
    , opportunityFilter : Evergreen.V8.Domain.ActivityFilter
    , activity : Evergreen.V8.ActivityUi.Model
    , focusedSection : Section
    , pendingColumn : PendingColumn
    , focusedItem : Maybe String
    , keyPrefix : KeyPrefix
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
    = OpportunityMsg Evergreen.V8.Opportunities.Msg
    | ProcessMsg Evergreen.V8.Processes.Msg
    | PendingMsg Evergreen.V8.Pending.Msg
    | WorkMsg Evergreen.V8.DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
    | UnlinkedFilter
    | ActivityMsg Evergreen.V8.ActivityUi.Msg
    | KeyDown KeyEvent
    | FocusedDom
    | ToastTick
    | DismissToast
