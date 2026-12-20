module Evergreen.V9.Opportunities exposing (..)

import Evergreen.V9.Box
import Evergreen.V9.Domain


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
    | Editor Evergreen.V9.Domain.Target Evergreen.V9.Domain.OpportunityFields
    | Confirmation Action Evergreen.V9.Domain.Ref


type Intent
    = SaveForm Evergreen.V9.Domain.Target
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
    | Dragging Evergreen.V9.Domain.Ref Evergreen.V9.Domain.Placement (Maybe ( Evergreen.V9.Domain.Rating, Evergreen.V9.Domain.Rating ))


type alias Model =
    { category : Maybe Evergreen.V9.Domain.Category
    , kind : Maybe Evergreen.V9.Domain.Kind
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
    = FilterCategory (Maybe Evergreen.V9.Domain.Category)
    | FilterKind (Maybe Evergreen.V9.Domain.Kind)
    | FilterStatus ViewStatus
    | Select String
    | OpenDetail String
    | Add
    | BoxAction Evergreen.V9.Box.Msg
    | Edit String
    | Close
    | Escape
    | SetText TextField String
    | SetCategory Evergreen.V9.Domain.Category
    | SetKind Evergreen.V9.Domain.Kind
    | SetRating Axis Evergreen.V9.Domain.Rating
    | SetValidation Validation
    | Save
    | Validate Evergreen.V9.Domain.Ref
    | Confirm Evergreen.V9.Domain.Ref
    | SendBox Evergreen.V9.Domain.Ref
    | Discard Evergreen.V9.Domain.Ref
    | Restore Evergreen.V9.Domain.Ref
    | Suggest Evergreen.V9.Domain.Ref Evergreen.V9.Domain.CompletionProposal
    | AskComplete Evergreen.V9.Domain.Ref
    | AskPurge Evergreen.V9.Domain.Ref
    | ConfirmAction
    | CancelAction
    | Ignore
    | DismissUndo
    | StartDrag String
    | DragOverCell Evergreen.V9.Domain.Rating Evergreen.V9.Domain.Rating
    | DropOnCell Evergreen.V9.Domain.Rating Evergreen.V9.Domain.Rating
    | CancelDrag
    | MoveKey String Direction Step
