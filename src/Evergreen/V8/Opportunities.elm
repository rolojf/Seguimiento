module Evergreen.V8.Opportunities exposing (..)

import Evergreen.V8.Box
import Evergreen.V8.Domain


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
    | Editor Evergreen.V8.Domain.Target Evergreen.V8.Domain.OpportunityFields
    | Confirmation Action Evergreen.V8.Domain.Ref


type Intent
    = SaveForm Evergreen.V8.Domain.Target
    | DeleteItem String
    | RestoreItem String
    | CompleteItem String
    | PurgeItem String
    | BoxItem String
    | ChangeItem


type Request
    = Idle
    | Waiting Intent


type DragState
    = Still
    | Dragging Evergreen.V8.Domain.Ref Evergreen.V8.Domain.Placement (Maybe ( Evergreen.V8.Domain.Rating, Evergreen.V8.Domain.Rating ))


type alias Model =
    { category : Maybe Evergreen.V8.Domain.Category
    , kind : Maybe Evergreen.V8.Domain.Kind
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
    = FilterCategory (Maybe Evergreen.V8.Domain.Category)
    | FilterKind (Maybe Evergreen.V8.Domain.Kind)
    | FilterStatus ViewStatus
    | Select String
    | Add
    | BoxAction Evergreen.V8.Box.Msg
    | Edit String
    | Close
    | Escape
    | SetText TextField String
    | SetCategory Evergreen.V8.Domain.Category
    | SetKind Evergreen.V8.Domain.Kind
    | SetRating Axis Evergreen.V8.Domain.Rating
    | SetValidation Validation
    | Save
    | Validate Evergreen.V8.Domain.Ref
    | Confirm Evergreen.V8.Domain.Ref
    | SendBox Evergreen.V8.Domain.Ref
    | Discard Evergreen.V8.Domain.Ref
    | Restore Evergreen.V8.Domain.Ref
    | Suggest Evergreen.V8.Domain.Ref Evergreen.V8.Domain.CompletionProposal
    | AskComplete Evergreen.V8.Domain.Ref
    | AskPurge Evergreen.V8.Domain.Ref
    | ConfirmAction
    | CancelAction
    | Ignore
    | DismissUndo
    | StartDrag String
    | DragOverCell Evergreen.V8.Domain.Rating Evergreen.V8.Domain.Rating
    | DropOnCell Evergreen.V8.Domain.Rating Evergreen.V8.Domain.Rating
    | CancelDrag
    | MoveKey String Direction Step
