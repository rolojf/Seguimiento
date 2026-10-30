module Evergreen.V4.Dashboard exposing (..)

import Evergreen.V4.DeepWork
import Evergreen.V4.Opportunities
import Evergreen.V4.Pending
import Evergreen.V4.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | WorkSection


type alias Model =
    { opportunities : Evergreen.V4.Opportunities.Model
    , processes : Evergreen.V4.Processes.Model
    , pending : Evergreen.V4.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , openSection : Maybe Section
    , deepWork : Evergreen.V4.DeepWork.Model
    , opportunityFilter : Maybe String
    }


type Msg
    = OpportunityMsg Evergreen.V4.Opportunities.Msg
    | ProcessMsg Evergreen.V4.Processes.Msg
    | PendingMsg Evergreen.V4.Pending.Msg
    | WorkMsg Evergreen.V4.DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
