module Evergreen.V7.Box exposing (..)

import Evergreen.V7.Domain


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Evergreen.V7.Domain.Ref
    | Pending Evergreen.V7.Domain.Ref
    | All Scope Int
