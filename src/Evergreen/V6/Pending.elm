module Evergreen.V6.Pending exposing (..)

import Evergreen.V6.ActivityUi
import Evergreen.V6.Box
import Evergreen.V6.Domain
import Evergreen.V6.WorkPlan


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V6.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V6.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation Evergreen.V6.WorkPlan.Link
    | NewRelation Evergreen.V6.Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V6.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V6.Domain.CompletionEdit
    , origin : Evergreen.V6.Domain.PendingOrigin
    , relation : Relation
    }


type alias Drag =
    { source : Evergreen.V6.Domain.Ref
    , owner : Evergreen.V6.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V6.Domain.Ref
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
    , rightOwner : Evergreen.V6.Domain.Owner
    }


type Msg
    = AddTask
    | AddSeparator
    | BoxAction Evergreen.V6.Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V6.Domain.Owner
    | ShiftChanged String
    | RelationChanged String
    | RelatedTitle String
    | RelatedCategory Evergreen.V6.Domain.Category
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V6.Domain.Ref
    | Toggle Evergreen.V6.Domain.Ref
    | ReviewClick Evergreen.V6.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V6.Domain.Ref
    | DiscardRow Evergreen.V6.Domain.Ref
    | PurgeLast Evergreen.V6.Domain.Owner Evergreen.V6.Domain.Ref
    | DeleteSeparator Evergreen.V6.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V6.Domain.Owner String
    | LeaveRow Evergreen.V6.Domain.Owner String
    | LeaveGroup Evergreen.V6.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusedInput
    | ActivityAction Evergreen.V6.ActivityUi.Msg
    | RightOwner Evergreen.V6.Domain.Owner
    | RestoreRow Evergreen.V6.Domain.Ref
    | PurgeRow Evergreen.V6.Domain.Ref
