module Evergreen.V2.Processes exposing (..)

import Evergreen.V2.Domain


type alias Draft =
    { client : String
    , kind : Maybe Evergreen.V2.Domain.ProcessKind
    , startDate : String
    , context : String
    }


type NotesAccess
    = EditableNotes
    | ReadOnlyNotes


type alias NotesDraft =
    { ref : Evergreen.V2.Domain.Ref
    , task : String
    , title : String
    , notes : String
    , opener : String
    }


type Editor
    = Browsing
    | Creating Draft
    | TakingNotes NotesAccess NotesDraft
    | Completing Evergreen.V2.Domain.Ref String
    | Purging Evergreen.V2.Domain.Ref String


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
        , filter : Evergreen.V2.Domain.ProcessStatus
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
    | SelectFilter Evergreen.V2.Domain.ProcessStatus
    | ChangeStatus Evergreen.V2.Domain.Ref String Evergreen.V2.Domain.TaskChange
    | SendTask Evergreen.V2.Domain.Ref String
    | WithdrawTask Evergreen.V2.Domain.Ref String
    | OpenNotes NotesAccess NotesDraft
    | EditNotes String
    | SaveNotes
    | AskComplete Evergreen.V2.Domain.Ref String
    | AskPurge Evergreen.V2.Domain.Ref String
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
