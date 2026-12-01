module Evergreen.V7.BoardApi exposing (..)

import Evergreen.V7.Domain
import Evergreen.V7.WorkPlan


type alias PendingPatch =
    { title : Maybe String
    , owner : Maybe Evergreen.V7.Domain.Owner
    , relation : Maybe (Maybe Evergreen.V7.WorkPlan.Link)
    }


type alias OpportunityPatch =
    { title : Maybe String
    , category : Maybe Evergreen.V7.Domain.Category
    , kind : Maybe Evergreen.V7.Domain.Kind
    , x : Maybe Evergreen.V7.Domain.Rating
    , y : Maybe Evergreen.V7.Domain.Rating
    , z : Maybe Evergreen.V7.Domain.Rating
    , notes : Maybe String
    , source : Maybe String
    }


type WriteOperation
    = NewPending Evergreen.V7.Domain.PendingFields (Maybe Evergreen.V7.WorkPlan.Link)
    | EditPending Evergreen.V7.Domain.Ref PendingPatch
    | DonePending Evergreen.V7.Domain.Ref
    | ConvertToWork Evergreen.V7.Domain.Ref Evergreen.V7.WorkPlan.Link Int
    | ConvertToPending Evergreen.V7.Domain.Ref
    | NewProcess Evergreen.V7.Domain.ProcessFields
    | NewOpportunity Evergreen.V7.Domain.OpportunityFields
    | EditOpportunity Evergreen.V7.Domain.Ref OpportunityPatch
    | SuggestDone Evergreen.V7.Domain.Ref
    | ManageAgenda (List Evergreen.V7.WorkPlan.Operation)


type WriteRequest
    = WriteRequest Int WriteOperation
