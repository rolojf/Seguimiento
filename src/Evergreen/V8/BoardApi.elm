module Evergreen.V8.BoardApi exposing (..)

import Evergreen.V8.Domain
import Evergreen.V8.WorkPlan


type alias PendingPatch =
    { title : Maybe String
    , owner : Maybe Evergreen.V8.Domain.Owner
    , relation : Maybe (Maybe Evergreen.V8.WorkPlan.Link)
    }


type alias OpportunityPatch =
    { title : Maybe String
    , category : Maybe Evergreen.V8.Domain.Category
    , kind : Maybe Evergreen.V8.Domain.Kind
    , x : Maybe Evergreen.V8.Domain.Rating
    , y : Maybe Evergreen.V8.Domain.Rating
    , z : Maybe Evergreen.V8.Domain.Rating
    , notes : Maybe String
    , source : Maybe String
    }


type WriteOperation
    = NewPending Evergreen.V8.Domain.PendingFields (Maybe Evergreen.V8.WorkPlan.Link)
    | EditPending Evergreen.V8.Domain.Ref PendingPatch
    | DonePending Evergreen.V8.Domain.Ref
    | ConvertToWork Evergreen.V8.Domain.Ref Evergreen.V8.WorkPlan.Link Int
    | ConvertToPending Evergreen.V8.Domain.Ref
    | NewProcess Evergreen.V8.Domain.ProcessFields
    | NewOpportunity Evergreen.V8.Domain.OpportunityFields
    | EditOpportunity Evergreen.V8.Domain.Ref OpportunityPatch
    | SuggestDone Evergreen.V8.Domain.Ref
    | ManageAgenda (List Evergreen.V8.WorkPlan.Operation)


type WriteRequest
    = WriteRequest Int WriteOperation
