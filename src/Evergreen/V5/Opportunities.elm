module Evergreen.V5.Opportunities exposing (..)

import Browser.Dom
import Evergreen.V5.Box
import Evergreen.V5.Domain


type ViewStatus
    = ActiveOnly
    | CompletedOnly
    | DiscardedOnly
    | BoxOnly


type Action
    = Complete
    | PermanentlyDelete


type Panel
    = Closed
    | Detail String
    | Editor Evergreen.V5.Domain.Target Evergreen.V5.Domain.OpportunityFields
    | Confirmation Action Evergreen.V5.Domain.Ref


type Intent
    = SaveForm Evergreen.V5.Domain.Target
    | DeleteItem String
    | RestoreItem String
    | CompleteItem String
    | PurgeItem String
    | BoxItem String
    | ChangeItem


type Request
    = Idle
    | Waiting Intent


type alias Point =
    { x : Float
    , y : Float
    }


type alias Drag =
    { token : Int
    , ref : Evergreen.V5.Domain.Ref
    , pointerId : Int
    , start : Point
    , current : Point
    , original : Evergreen.V5.Domain.Placement
    }


type DragState
    = Still
    | Measuring Drag
    | Moving Drag Browser.Dom.Element


type alias Model =
    { category : Maybe Evergreen.V5.Domain.Category
    , kind : Maybe Evergreen.V5.Domain.Kind
    , status : ViewStatus
    , panel : Panel
    , request : Request
    , undo : Maybe String
    , error : Maybe String
    , drag : DragState
    , dragToken : Int
    , skipClick : Maybe String
    }


type TextField
    = Title
    | Notes
    | Source


type Axis
    = Ease
    | Nearness
    | Potential


type Validation
    = Proposed
    | Validated


type Direction
    = Left
    | Right
    | Up
    | Down


type Step
    = Cell
    | Fine


type Msg
    = FilterCategory (Maybe Evergreen.V5.Domain.Category)
    | FilterKind (Maybe Evergreen.V5.Domain.Kind)
    | FilterStatus ViewStatus
    | Select String
    | Add
    | BoxAction Evergreen.V5.Box.Msg
    | Edit String
    | Close
    | Escape
    | SetText TextField String
    | SetCategory Evergreen.V5.Domain.Category
    | SetKind Evergreen.V5.Domain.Kind
    | SetRating Axis Evergreen.V5.Domain.Rating
    | SetValidation Validation
    | Save
    | Validate Evergreen.V5.Domain.Ref
    | Confirm Evergreen.V5.Domain.Ref
    | SendBox Evergreen.V5.Domain.Ref
    | Discard Evergreen.V5.Domain.Ref
    | Restore Evergreen.V5.Domain.Ref
    | Suggest Evergreen.V5.Domain.Ref Evergreen.V5.Domain.CompletionProposal
    | AskComplete Evergreen.V5.Domain.Ref
    | AskPurge Evergreen.V5.Domain.Ref
    | ConfirmAction
    | CancelAction
    | Ignore
    | DismissUndo
    | StartDrag String Int Point
    | GotBounds Int (Result Browser.Dom.Error Browser.Dom.Element)
    | MovePointer Int Point
    | EndDrag Int Point
    | CancelDrag
    | MoveKey String Direction Step
