module Evergreen.V5.Dashboard exposing (..)

import Evergreen.V5.DeepWork
import Evergreen.V5.Opportunities
import Evergreen.V5.Pending
import Evergreen.V5.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | WorkSection


type alias Model =
    { opportunities : Evergreen.V5.Opportunities.Model
    , processes : Evergreen.V5.Processes.Model
    , pending : Evergreen.V5.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , openSection : Maybe Section
    , deepWork : Evergreen.V5.DeepWork.Model
    , opportunityFilter : Maybe String
    }


type Msg
    = OpportunityMsg Evergreen.V5.Opportunities.Msg
    | ProcessMsg Evergreen.V5.Processes.Msg
    | PendingMsg Evergreen.V5.Pending.Msg
    | WorkMsg Evergreen.V5.DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
