module Evergreen.V6.Box exposing (..)

import Evergreen.V6.Domain


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Evergreen.V6.Domain.Ref
    | Pending Evergreen.V6.Domain.Ref
    | All Scope Int
