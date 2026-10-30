module Evergreen.V4.Pending exposing (..)

import Evergreen.V4.Box
import Evergreen.V4.Domain
import Evergreen.V4.WorkPlan


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V4.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V4.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation Evergreen.V4.WorkPlan.Link
    | NewRelation Evergreen.V4.Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V4.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V4.Domain.CompletionEdit
    , origin : Evergreen.V4.Domain.PendingOrigin
    , relation : Relation
    }


type alias Drag =
    { source : Evergreen.V4.Domain.Ref
    , owner : Evergreen.V4.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V4.Domain.Ref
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
    }


type Msg
    = AddTask
    | AddSeparator
    | BoxAction Evergreen.V4.Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V4.Domain.Owner
    | ShiftChanged String
    | RelationChanged String
    | RelatedTitle String
    | RelatedCategory Evergreen.V4.Domain.Category
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V4.Domain.Ref
    | Toggle Evergreen.V4.Domain.Ref
    | ReviewClick Evergreen.V4.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V4.Domain.Ref
    | DiscardRow Evergreen.V4.Domain.Ref
    | PurgeLast Evergreen.V4.Domain.Owner Evergreen.V4.Domain.Ref
    | DeleteSeparator Evergreen.V4.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V4.Domain.Owner String
    | LeaveRow Evergreen.V4.Domain.Owner String
    | LeaveGroup Evergreen.V4.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusedInput
