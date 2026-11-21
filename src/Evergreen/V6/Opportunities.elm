module Evergreen.V6.Opportunities exposing (..)

import Browser.Dom
import Evergreen.V6.Box
import Evergreen.V6.Domain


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
    | Editor Evergreen.V6.Domain.Target Evergreen.V6.Domain.OpportunityFields
    | Confirmation Action Evergreen.V6.Domain.Ref


type Intent
    = SaveForm Evergreen.V6.Domain.Target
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
    , ref : Evergreen.V6.Domain.Ref
    , pointerId : Int
    , start : Point
    , current : Point
    , original : Evergreen.V6.Domain.Placement
    }


type DragState
    = Still
    | Measuring Drag
    | Moving Drag Browser.Dom.Element


type alias Model =
    { category : Maybe Evergreen.V6.Domain.Category
    , kind : Maybe Evergreen.V6.Domain.Kind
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
    = FilterCategory (Maybe Evergreen.V6.Domain.Category)
    | FilterKind (Maybe Evergreen.V6.Domain.Kind)
    | FilterStatus ViewStatus
    | Select String
    | Add
    | BoxAction Evergreen.V6.Box.Msg
    | Edit String
    | Close
    | Escape
    | SetText TextField String
    | SetCategory Evergreen.V6.Domain.Category
    | SetKind Evergreen.V6.Domain.Kind
    | SetRating Axis Evergreen.V6.Domain.Rating
    | SetValidation Validation
    | Save
    | Validate Evergreen.V6.Domain.Ref
    | Confirm Evergreen.V6.Domain.Ref
    | SendBox Evergreen.V6.Domain.Ref
    | Discard Evergreen.V6.Domain.Ref
    | Restore Evergreen.V6.Domain.Ref
    | Suggest Evergreen.V6.Domain.Ref Evergreen.V6.Domain.CompletionProposal
    | AskComplete Evergreen.V6.Domain.Ref
    | AskPurge Evergreen.V6.Domain.Ref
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
