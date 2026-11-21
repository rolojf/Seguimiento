module Evergreen.V6.Dashboard exposing (..)

import Evergreen.V6.ActivityUi
import Evergreen.V6.DeepWork
import Evergreen.V6.Domain
import Evergreen.V6.Opportunities
import Evergreen.V6.Pending
import Evergreen.V6.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | WorkSection


type alias Model =
    { opportunities : Evergreen.V6.Opportunities.Model
    , processes : Evergreen.V6.Processes.Model
    , pending : Evergreen.V6.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , openSection : Maybe Section
    , deepWork : Evergreen.V6.DeepWork.Model
    , opportunityFilter : Evergreen.V6.Domain.ActivityFilter
    , activity : Evergreen.V6.ActivityUi.Model
    }


type Msg
    = OpportunityMsg Evergreen.V6.Opportunities.Msg
    | ProcessMsg Evergreen.V6.Processes.Msg
    | PendingMsg Evergreen.V6.Pending.Msg
    | WorkMsg Evergreen.V6.DeepWork.Msg
    | ToggleSection Section
    | OpenSection Section
    | ClearFilters
    | UnlinkedFilter
    | ActivityMsg Evergreen.V6.ActivityUi.Msg
