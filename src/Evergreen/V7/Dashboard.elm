module Evergreen.V7.Dashboard exposing (..)

import Evergreen.V7.ActivityUi
import Evergreen.V7.DeepWork
import Evergreen.V7.Domain
import Evergreen.V7.Opportunities
import Evergreen.V7.Pending
import Evergreen.V7.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | WorkSection


type PendingColumn
    = LeftCol
    | MiddleCol
    | RightCol


type KeyPrefix
    = NoPrefix
    | CtrlCPrefix


type alias Model =
    { opportunities : Evergreen.V7.Opportunities.Model
    , processes : Evergreen.V7.Processes.Model
    , pending : Evergreen.V7.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , openSection : Maybe Section
    , deepWork : Evergreen.V7.DeepWork.Model
    , opportunityFilter : Evergreen.V7.Domain.ActivityFilter
    , activity : Evergreen.V7.ActivityUi.Model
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
    = OpportunityMsg Evergreen.V7.Opportunities.Msg
    | ProcessMsg Evergreen.V7.Processes.Msg
    | PendingMsg Evergreen.V7.Pending.Msg
    | WorkMsg Evergreen.V7.DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
    | UnlinkedFilter
    | ActivityMsg Evergreen.V7.ActivityUi.Msg
    | KeyDown KeyEvent
    | FocusedDom
