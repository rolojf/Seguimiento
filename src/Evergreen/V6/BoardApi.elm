module Evergreen.V6.BoardApi exposing (..)

import Evergreen.V6.Domain
import Evergreen.V6.WorkPlan


type WriteOperation
    = NewPending Evergreen.V6.Domain.PendingFields (Maybe Evergreen.V6.WorkPlan.Link)
    | DonePending Evergreen.V6.Domain.Ref
    | NewProcess Evergreen.V6.Domain.ProcessFields
    | NewOpportunity Evergreen.V6.Domain.OpportunityFields
    | SuggestDone Evergreen.V6.Domain.Ref
    | ProposeWork (List Evergreen.V6.WorkPlan.Edit)


type WriteRequest
    = WriteRequest Int WriteOperation
