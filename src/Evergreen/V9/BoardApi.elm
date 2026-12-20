module Evergreen.V9.BoardApi exposing (..)

import Evergreen.V9.Domain
import Evergreen.V9.WorkPlan


type alias PendingPatch =
    { title : Maybe String
    , owner : Maybe Evergreen.V9.Domain.Owner
    , relation : Maybe (Maybe Evergreen.V9.WorkPlan.Link)
    }


type BoxKind
    = BoxPendingKind
    | BoxWorkKind
    | BoxOpportunityKind


type alias OpportunityPatch =
    { title : Maybe String
    , category : Maybe Evergreen.V9.Domain.Category
    , kind : Maybe Evergreen.V9.Domain.Kind
    , x : Maybe Evergreen.V9.Domain.Rating
    , y : Maybe Evergreen.V9.Domain.Rating
    , z : Maybe Evergreen.V9.Domain.Rating
    , notes : Maybe String
    , source : Maybe String
    }


type WriteOperation
    = NewPending Evergreen.V9.Domain.PendingFields (Maybe Evergreen.V9.WorkPlan.Link)
    | EditPending Evergreen.V9.Domain.Ref PendingPatch
    | DonePending Evergreen.V9.Domain.Ref
    | MovePending Evergreen.V9.Domain.Ref Int Int
    | NewSeparator String Evergreen.V9.Domain.Owner
    | EditSeparator Evergreen.V9.Domain.Ref String (Maybe Evergreen.V9.Domain.Owner)
    | DeleteSeparator Evergreen.V9.Domain.Ref
    | ConvertToWork Evergreen.V9.Domain.Ref Evergreen.V9.WorkPlan.Link Int
    | ConvertToPending Evergreen.V9.Domain.Ref
    | MoveToBox BoxKind Evergreen.V9.Domain.Ref
    | ReactivateFromBox BoxKind Evergreen.V9.Domain.Ref
    | NewProcess Evergreen.V9.Domain.ProcessFields
    | NewOpportunity Evergreen.V9.Domain.OpportunityFields
    | EditOpportunity Evergreen.V9.Domain.Ref OpportunityPatch
    | SuggestDone Evergreen.V9.Domain.Ref
    | ManageAgenda (List Evergreen.V9.WorkPlan.Operation)


type WriteRequest
    = WriteRequest Int WriteOperation
