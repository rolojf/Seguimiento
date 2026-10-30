module Evergreen.V4.BoardApi exposing (..)

import Evergreen.V4.Domain
import Evergreen.V4.WorkPlan


type WriteOperation
    = NewPending Evergreen.V4.Domain.PendingFields (Maybe Evergreen.V4.WorkPlan.Link)
    | DonePending Evergreen.V4.Domain.Ref
    | NewProcess Evergreen.V4.Domain.ProcessFields
    | NewOpportunity Evergreen.V4.Domain.OpportunityFields
    | SuggestDone Evergreen.V4.Domain.Ref
    | ProposeWork (List Evergreen.V4.WorkPlan.Edit)


type WriteRequest
    = WriteRequest Int WriteOperation
