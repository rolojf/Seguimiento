module Evergreen.V7.Pending exposing (..)

import Evergreen.V7.ActivityUi
import Evergreen.V7.Box
import Evergreen.V7.Domain
import Evergreen.V7.WorkPlan


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V7.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V7.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation Evergreen.V7.WorkPlan.Link
    | NewRelation Evergreen.V7.Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V7.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V7.Domain.CompletionEdit
    , origin : Evergreen.V7.Domain.PendingOrigin
    , relation : Relation
    }


type alias Drag =
    { source : Evergreen.V7.Domain.Ref
    , owner : Evergreen.V7.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V7.Domain.Ref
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
    | BoxItems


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
    , rightOwner : Evergreen.V7.Domain.Owner
    , focusNext : Bool
    }


type Msg
    = AddTask
    | AddSeparator
    | BoxAction Evergreen.V7.Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V7.Domain.Owner
    | ShiftChanged String
    | RelationChanged String
    | RelatedTitle String
    | RelatedCategory Evergreen.V7.Domain.Category
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V7.Domain.Ref
    | Toggle Evergreen.V7.Domain.Ref
    | ReviewClick Evergreen.V7.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V7.Domain.Ref
    | DiscardRow Evergreen.V7.Domain.Ref
    | PurgeLast Evergreen.V7.Domain.Owner Evergreen.V7.Domain.Ref
    | DeleteSeparator Evergreen.V7.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V7.Domain.Owner String
    | LeaveRow Evergreen.V7.Domain.Owner String
    | LeaveGroup Evergreen.V7.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusNextFrame
    | FocusedInput
    | ActivityAction Evergreen.V7.ActivityUi.Msg
    | RightOwner Evergreen.V7.Domain.Owner
    | RestoreRow Evergreen.V7.Domain.Ref
    | PurgeRow Evergreen.V7.Domain.Ref
