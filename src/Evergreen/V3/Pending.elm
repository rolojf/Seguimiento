module Evergreen.V3.Pending exposing (..)

import Evergreen.V3.Domain


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V3.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V3.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V3.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V3.Domain.CompletionEdit
    , origin : Evergreen.V3.Domain.PendingOrigin
    }


type alias Drag =
    { source : Evergreen.V3.Domain.Ref
    , owner : Evergreen.V3.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V3.Domain.Ref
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
    | OwnerChanged Evergreen.V3.Domain.Owner
    | ShiftChanged String
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V3.Domain.Ref
    | Toggle Evergreen.V3.Domain.Ref
    | ReviewClick Evergreen.V3.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V3.Domain.Ref
    | DiscardRow Evergreen.V3.Domain.Ref
    | PurgeLast Evergreen.V3.Domain.Owner Evergreen.V3.Domain.Ref
    | DeleteSeparator Evergreen.V3.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V3.Domain.Owner String
    | LeaveRow Evergreen.V3.Domain.Owner String
    | LeaveGroup Evergreen.V3.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusedInput
