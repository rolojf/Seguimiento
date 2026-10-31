module Evergreen.V5.Box exposing (..)

import Evergreen.V5.Domain


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Evergreen.V5.Domain.Ref
    | Pending Evergreen.V5.Domain.Ref
    | All Scope Int
