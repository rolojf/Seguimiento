module Evergreen.V9.Pending exposing (..)

import Evergreen.V9.ActivityUi
import Evergreen.V9.Box
import Evergreen.V9.Domain
import Evergreen.V9.RelationSelect
import Evergreen.V9.WorkPlan


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V9.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V9.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation Evergreen.V9.WorkPlan.Link
    | NewRelation Evergreen.V9.Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V9.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V9.Domain.CompletionEdit
    , origin : Evergreen.V9.Domain.PendingOrigin
    , relation : Relation
    , relationSelect : Evergreen.V9.RelationSelect.Model
    }


type WorkKind
    = InlineWork
    | InlineAppointment


type alias WorkDraft =
    { kind : WorkKind
    , title : String
    , relation : Relation
    , count : String
    , relationSelect : Evergreen.V9.RelationSelect.Model
    , error : Maybe String
    , parentBefore : Maybe (List String)
    }


type alias Drag =
    { source : Evergreen.V9.Domain.Ref
    , owner : Evergreen.V9.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V9.Domain.Ref
    , token : Int
    , deadline : Float
    }


type Ui
    = Browsing
    | Editing Draft
    | EditingWork WorkDraft
    | ConfirmingPurgeAll Evergreen.V9.Domain.Owner (List Evergreen.V9.Domain.Ref)
    | ConfirmingPurgeOld Evergreen.V9.Domain.Owner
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
    | ParentChange
    | StatusChange


type alias Model =
    { ui : Ui
    , filter : ItemFilter
    , submitting : Submission
    , error : Maybe String
    , nextReview : Int
    , rightOwner : Evergreen.V9.Domain.Owner
    , selectedOwner : Evergreen.V9.Domain.Owner
    , draggedId : Maybe String
    , focusNext : Bool
    }


type RelatedAxis
    = Ease
    | Nearness
    | Potential


type Msg
    = AddTask
    | AddSeparator
    | AddWork
    | BoxAction Evergreen.V9.Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V9.Domain.Owner
    | ShiftChanged String
    | RelationSelectMsg Evergreen.V9.RelationSelect.Msg
    | WorkRelationSelectMsg Evergreen.V9.RelationSelect.Msg
    | WorkKindChanged String
    | WorkTitleChanged String
    | WorkCountChanged String
    | SaveWork
    | CreateWorkParent
    | RelatedTitle String
    | RelatedCategory Evergreen.V9.Domain.Category
    | RelatedKind Evergreen.V9.Domain.Kind
    | RelatedRating RelatedAxis Evergreen.V9.Domain.Rating
    | RelatedProposed Bool
    | RelatedNotes String
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V9.Domain.Ref
    | Toggle Evergreen.V9.Domain.Ref
    | ReviewClick Evergreen.V9.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V9.Domain.Ref
    | DiscardRow Evergreen.V9.Domain.Ref
    | AskPurgeAll Evergreen.V9.Domain.Owner (List Evergreen.V9.Domain.Ref)
    | ConfirmPurgeAll
    | CancelPurgeAll
    | AskPurgeOldCompleted Evergreen.V9.Domain.Owner
    | ConfirmPurgeOldCompleted
    | CancelPurgeOldCompleted
    | PurgeOne Evergreen.V9.Domain.Owner Evergreen.V9.Domain.Ref
    | DeleteSeparator Evergreen.V9.Domain.Ref
    | Filter ItemFilter
    | SelectOwner Evergreen.V9.Domain.Owner
    | BeginDrag Drag
    | HoverRow Evergreen.V9.Domain.Owner String
    | LeaveRow Evergreen.V9.Domain.Owner String
    | LeaveGroup Evergreen.V9.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | DropOnRow String
    | DragNoop
    | FocusNextFrame
    | FocusedInput
    | ActivityAction Evergreen.V9.ActivityUi.Msg
    | RightOwner Evergreen.V9.Domain.Owner
    | RestoreRow Evergreen.V9.Domain.Ref
    | PurgeRow Evergreen.V9.Domain.Ref
