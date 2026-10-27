module Evergreen.V3.Dashboard exposing (..)

import Evergreen.V3.Box
import Evergreen.V3.Opportunities
import Evergreen.V3.Pending
import Evergreen.V3.Processes


type Section
    = MapSection
    | ProcessSection
    | PendingSection
    | BoxSection


type alias Model =
    { opportunities : Evergreen.V3.Opportunities.Model
    , processes : Evergreen.V3.Processes.Model
    , pending : Evergreen.V3.Pending.Model
    , active : Maybe Section
    , message : Maybe (Result String String)
    , boxOpen : Bool
    }


type Msg
    = OpportunityMsg Evergreen.V3.Opportunities.Msg
    | ProcessMsg Evergreen.V3.Processes.Msg
    | PendingMsg Evergreen.V3.Pending.Msg
    | BoxMsg Evergreen.V3.Box.Msg
