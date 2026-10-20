module Evergreen.V2.Dashboard exposing (..)

import Evergreen.V2.Opportunities
import Evergreen.V2.Pending
import Evergreen.V2.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection


type alias Model =
    { opportunities : Evergreen.V2.Opportunities.Model
    , processes : Evergreen.V2.Processes.Model
    , pending : Evergreen.V2.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    }


type Msg
    = OpportunityMsg Evergreen.V2.Opportunities.Msg
    | ProcessMsg Evergreen.V2.Processes.Msg
    | PendingMsg Evergreen.V2.Pending.Msg
