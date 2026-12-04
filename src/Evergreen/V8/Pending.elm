module Evergreen.V8.Pending exposing (..)

import Evergreen.V8.ActivityUi
import Evergreen.V8.Box
import Evergreen.V8.Domain
import Evergreen.V8.RelationSelect
import Evergreen.V8.WorkPlan


type RecordState
    = Active
    | Finished
    | Discarded


type DraftTarget
    = Adding
    | Saved Evergreen.V8.Domain.Ref RecordState


type DraftContent
    = TaskDraft String Evergreen.V8.Domain.PendingStatus
    | BlankDraft
    | SeparatorDraft String


type Relation
    = NoRelation
    | ExistingRelation Evergreen.V8.WorkPlan.Link
    | NewRelation Evergreen.V8.Domain.OpportunityFields


type alias Draft =
    { target : DraftTarget
    , content : DraftContent
    , owner : Evergreen.V8.Domain.Owner
    , shift : String
    , orderRevision : Int
    , completion : Evergreen.V8.Domain.CompletionEdit
    , origin : Evergreen.V8.Domain.PendingOrigin
    , relation : Relation
    , relationSelect : Evergreen.V8.RelationSelect.Model
    }


type WorkKind
    = InlineWork
    | InlineAppointment


type alias WorkDraft =
    { kind : WorkKind
    , title : String
    , relation : Relation
    , count : String
    , relationSelect : Evergreen.V8.RelationSelect.Model
    , error : Maybe String
    , parentBefore : Maybe (List String)
    }


type alias Drag =
    { source : Evergreen.V8.Domain.Ref
    , owner : Evergreen.V8.Domain.Owner
    , revision : Int
    , ids : List String
    , destination : Maybe String
    }


type alias ReviewWait =
    { ref : Evergreen.V8.Domain.Ref
    , token : Int
    , deadline : Float
    }


type Ui
    = Browsing
    | Editing Draft
    | EditingWork WorkDraft
    | ConfirmingPurgeAll Evergreen.V8.Domain.Owner (List Evergreen.V8.Domain.Ref)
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
    , rightOwner : Evergreen.V8.Domain.Owner
    , focusNext : Bool
    }


type Msg
    = AddTask
    | AddSeparator
    | AddWork
    | BoxAction Evergreen.V8.Box.Msg
    | Edit String
    | ContentChanged String
    | KindChanged String
    | OwnerChanged Evergreen.V8.Domain.Owner
    | ShiftChanged String
    | RelationSelectMsg Evergreen.V8.RelationSelect.Msg
    | WorkRelationSelectMsg Evergreen.V8.RelationSelect.Msg
    | WorkKindChanged String
    | WorkTitleChanged String
    | WorkCountChanged String
    | SaveWork
    | CreateWorkParent
    | RelatedTitle String
    | RelatedCategory Evergreen.V8.Domain.Category
    | RelatedKind Evergreen.V8.Domain.Kind
    | CompletionChanged String
    | Save
    | Retry
    | Refresh
    | Cancel
    | DiscardEdit
    | RestoreEdit
    | PurgeEdit
    | SendBox Evergreen.V8.Domain.Ref
    | Toggle Evergreen.V8.Domain.Ref
    | ReviewClick Evergreen.V8.Domain.Ref Float
    | ReviewElapsed ReviewWait
    | Confirm Evergreen.V8.Domain.Ref
    | DiscardRow Evergreen.V8.Domain.Ref
    | AskPurgeAll Evergreen.V8.Domain.Owner (List Evergreen.V8.Domain.Ref)
    | ConfirmPurgeAll
    | CancelPurgeAll
    | PurgeOne Evergreen.V8.Domain.Owner Evergreen.V8.Domain.Ref
    | DeleteSeparator Evergreen.V8.Domain.Ref
    | Filter ItemFilter
    | BeginDrag Drag
    | HoverRow Evergreen.V8.Domain.Owner String
    | LeaveRow Evergreen.V8.Domain.Owner String
    | LeaveGroup Evergreen.V8.Domain.Owner
    | ReleaseDrag
    | CancelDrag
    | FocusNextFrame
    | FocusedInput
    | ActivityAction Evergreen.V8.ActivityUi.Msg
    | RightOwner Evergreen.V8.Domain.Owner
    | RestoreRow Evergreen.V8.Domain.Ref
    | PurgeRow Evergreen.V8.Domain.Ref
