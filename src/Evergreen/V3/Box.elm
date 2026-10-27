module Evergreen.V3.Box exposing (..)

import Evergreen.V3.Domain


type Msg
    = Toggle
    | Opportunity Evergreen.V3.Domain.Ref
    | Pending Evergreen.V3.Domain.Ref
    | All Int
