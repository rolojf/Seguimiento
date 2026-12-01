module Evergreen.V7.Opportunities exposing (..)

import Evergreen.V7.Box
import Evergreen.V7.Domain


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
    | Editor Evergreen.V7.Domain.Target Evergreen.V7.Domain.OpportunityFields
    | Confirmation Action Evergreen.V7.Domain.Ref


type Intent
    = SaveForm Evergreen.V7.Domain.Target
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
    | Dragging Evergreen.V7.Domain.Ref Evergreen.V7.Domain.Placement (Maybe ( Evergreen.V7.Domain.Rating, Evergreen.V7.Domain.Rating ))


type alias Model =
    { category : Maybe Evergreen.V7.Domain.Category
    , kind : Maybe Evergreen.V7.Domain.Kind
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
    = FilterCategory (Maybe Evergreen.V7.Domain.Category)
    | FilterKind (Maybe Evergreen.V7.Domain.Kind)
    | FilterStatus ViewStatus
    | Select String
    | Add
    | BoxAction Evergreen.V7.Box.Msg
    | Edit String
    | Close
    | Escape
    | SetText TextField String
    | SetCategory Evergreen.V7.Domain.Category
    | SetKind Evergreen.V7.Domain.Kind
    | SetRating Axis Evergreen.V7.Domain.Rating
    | SetValidation Validation
    | Save
    | Validate Evergreen.V7.Domain.Ref
    | Confirm Evergreen.V7.Domain.Ref
    | SendBox Evergreen.V7.Domain.Ref
    | Discard Evergreen.V7.Domain.Ref
    | Restore Evergreen.V7.Domain.Ref
    | Suggest Evergreen.V7.Domain.Ref Evergreen.V7.Domain.CompletionProposal
    | AskComplete Evergreen.V7.Domain.Ref
    | AskPurge Evergreen.V7.Domain.Ref
    | ConfirmAction
    | CancelAction
    | Ignore
    | DismissUndo
    | StartDrag String
    | DragOverCell Evergreen.V7.Domain.Rating Evergreen.V7.Domain.Rating
    | DropOnCell Evergreen.V7.Domain.Rating Evergreen.V7.Domain.Rating
    | CancelDrag
    | MoveKey String Direction Step
