module Evergreen.V8.Box exposing (..)

import Evergreen.V8.Domain


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Evergreen.V8.Domain.Ref
    | Pending Evergreen.V8.Domain.Ref
    | All Scope Int
