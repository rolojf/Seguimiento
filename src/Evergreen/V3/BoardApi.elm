module Evergreen.V3.BoardApi exposing (..)

import Evergreen.V3.Domain


type WriteRequest
    = WriteRequest Int WriteOperation


type WriteOperation
    = NewPending Evergreen.V3.Domain.PendingFields
    | DonePending Evergreen.V3.Domain.Ref
    | NewProcess Evergreen.V3.Domain.ProcessFields
    | NewOpportunity Evergreen.V3.Domain.OpportunityFields
    | SuggestDone Evergreen.V3.Domain.Ref
