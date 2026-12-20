module Evergreen.V9.Box exposing (..)

import Evergreen.V9.Domain


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Evergreen.V9.Domain.Ref
    | Pending Evergreen.V9.Domain.Ref
    | All Scope Int
