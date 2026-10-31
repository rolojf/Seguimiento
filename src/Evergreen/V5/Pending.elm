module Evergreen.V5.Pending exposing (..)

import Evergreen.V5.Box
import Evergreen.V5.Domain
import Evergreen.V5.WorkPlan


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V5.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V5.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation Evergreen.V5.WorkPlan.Link
    | NewRelation Evergreen.V5.Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V5.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V5.Domain.CompletionEdit
    , origin : Evergreen.V5.Domain.PendingOrigin
    , relation : Relation
    }


type alias Drag =
    { source : Evergreen.V5.Domain.Ref
    , owner : Evergreen.V5.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V5.Domain.Ref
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
    | BoxAction Evergreen.V5.Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V5.Domain.Owner
    | ShiftChanged String
    | RelationChanged String
    | RelatedTitle String
    | RelatedCategory Evergreen.V5.Domain.Category
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V5.Domain.Ref
    | Toggle Evergreen.V5.Domain.Ref
    | ReviewClick Evergreen.V5.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V5.Domain.Ref
    | DiscardRow Evergreen.V5.Domain.Ref
    | PurgeLast Evergreen.V5.Domain.Owner Evergreen.V5.Domain.Ref
    | DeleteSeparator Evergreen.V5.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V5.Domain.Owner String
    | LeaveRow Evergreen.V5.Domain.Owner String
    | LeaveGroup Evergreen.V5.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusedInput
