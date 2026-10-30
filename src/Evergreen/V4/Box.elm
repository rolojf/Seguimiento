module Evergreen.V4.Box exposing (..)

import Evergreen.V4.Domain


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Evergreen.V4.Domain.Ref
    | Pending Evergreen.V4.Domain.Ref
    | All Scope Int
