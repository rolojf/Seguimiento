module Evergreen.V5.BoardApi exposing (..)

import Evergreen.V5.Domain
import Evergreen.V5.WorkPlan


type WriteOperation
    = NewPending Evergreen.V5.Domain.PendingFields (Maybe Evergreen.V5.WorkPlan.Link)
    | DonePending Evergreen.V5.Domain.Ref
    | NewProcess Evergreen.V5.Domain.ProcessFields
    | NewOpportunity Evergreen.V5.Domain.OpportunityFields
    | SuggestDone Evergreen.V5.Domain.Ref
    | ProposeWork (List Evergreen.V5.WorkPlan.Edit)


type WriteRequest
    = WriteRequest Int WriteOperation
