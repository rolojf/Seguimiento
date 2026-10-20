module Evergreen.V2.Pending exposing (..)

import Evergreen.V2.Domain


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V2.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V2.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V2.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V2.Domain.CompletionEdit
    , origin : Evergreen.V2.Domain.PendingOrigin
    }


type alias Drag =
    { source : Evergreen.V2.Domain.Ref
    , owner : Evergreen.V2.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V2.Domain.Ref
    , token : Int
    , deadline : Float
    }


type Ui
    = Browsing
    | Editing Draft
    | Dragging Drag
    | Reviewing ReviewWait


type ItemFilter
    = ActiveItems
    | CompletedItems
    | DiscardedItems


type Submission
    = Idle
    | SaveChange
    | StatusChange


type alias Model =
    { ui : Ui
    , filter : ItemFilter
    , submitting : Submission
    , error : Maybe String
    , nextReview : Int
    }


type Msg
    = AddTask
    | AddSeparator
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V2.Domain.Owner
    | ShiftChanged String
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | Toggle Evergreen.V2.Domain.Ref
    | ReviewClick Evergreen.V2.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V2.Domain.Ref
    | DiscardRow Evergreen.V2.Domain.Ref
    | PurgeLast Evergreen.V2.Domain.Owner Evergreen.V2.Domain.Ref
    | DeleteSeparator Evergreen.V2.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V2.Domain.Owner String
    | LeaveRow Evergreen.V2.Domain.Owner String
    | LeaveGroup Evergreen.V2.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusedInput
