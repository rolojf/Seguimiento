module Evergreen.V6.Processes exposing (..)

import Evergreen.V6.Domain


type alias Draft =
    { client : String
    , kind : Maybe Evergreen.V6.Domain.ProcessKind
    , startDate : String
    , context : String
    }


type NotesAccess
    = EditableNotes
    | ReadOnlyNotes


type alias NotesDraft =
    { ref : Evergreen.V6.Domain.Ref
    , task : String
    , title : String
    , notes : String
    , opener : String
    }


type Editor
    = Browsing
    | Creating Draft
    | TakingNotes NotesAccess NotesDraft
    | Completing Evergreen.V6.Domain.Ref String
    | Purging Evergreen.V6.Domain.Ref String


type alias TipRef =
    { process : String
    , task : String
    }


type Tooltip
    = Hidden
    | Hovered TipRef
    | Focused TipRef


type Model
    = Model
        { editor : Editor
        , error : String
        , tooltip : Tooltip
        , filter : Evergreen.V6.Domain.ProcessStatus
        , focus : Maybe String
        }


type Field
    = Client
    | Kind
    | StartDate
    | Context


type Msg
    = AddProcess
    | Cancel
    | Edit Field String
    | Create
    | SelectFilter Evergreen.V6.Domain.ProcessStatus
    | ChangeStatus Evergreen.V6.Domain.Ref String Evergreen.V6.Domain.TaskChange
    | SendTask Evergreen.V6.Domain.Ref String
    | WithdrawTask Evergreen.V6.Domain.Ref String
    | OpenNotes NotesAccess NotesDraft
    | EditNotes String
    | SaveNotes
    | AskComplete Evergreen.V6.Domain.Ref String
    | AskPurge Evergreen.V6.Domain.Ref String
    | ConfirmAction
    | CloseDialog
    | FocusAt String
    | FocusNext
    | FocusedElement
    | HoverTip TipRef
    | FocusTip TipRef
    | LeaveTip TipRef
    | BlurTip TipRef
    | CloseTip
