module Evergreen.V9.DeepWork exposing (..)

import Browser.Dom
import Dict
import Evergreen.V9.ActivityUi
import Evergreen.V9.Calendar
import Evergreen.V9.Domain
import Evergreen.V9.RelationSelect
import Evergreen.V9.WorkDate
import Evergreen.V9.WorkPlan
import Time


type alias Anchor =
    { x : Float
    , y : Float
    }


type DraftMode
    = ClosedEditor
    | NewWork
    | EditWork Evergreen.V9.WorkPlan.Ref
    | AtSlot Evergreen.V9.WorkPlan.Slot Anchor


type DraftKind
    = WorkDraft
    | AppointmentDraft


type alias BlockMenu =
    { work : String
    , block : String
    , selected : String
    , anchor : Anchor
    }


type Drag
    = WholeWork String
    | OneBlock String String


type Listing
    = NoListing
    | OpenWorks
    | ArchivedWorks


type Request
    = Idle
    | SavingWork
    | SavingParent


type alias Model =
    { day : Evergreen.V9.WorkDate.Day
    , clock : Maybe Int
    , scope : Evergreen.V9.Calendar.Scope
    , title : String
    , link : String
    , count : String
    , unscheduledOpen : Bool
    , overdueOpen : Bool
    , highlightedBlock : Maybe ( String, String )
    , relationSelect : Evergreen.V9.RelationSelect.Model
    , editor : DraftMode
    , draftKind : DraftKind
    , viewport :
        { width : Int
        , height : Int
        }
    , blocking : Bool
    , menu : Maybe BlockMenu
    , chosen : Maybe Drag
    , drag : Maybe Drag
    , moveDate : String
    , moveTime : String
    , lunchStart : String
    , lunchEnd : String
    , lunchEditing : Bool
    , error : Maybe String
    , listing : Listing
    , parentTitle : String
    , parentCategory : Evergreen.V9.Domain.Category
    , parentKind : Evergreen.V9.Domain.Kind
    , parentEase : Evergreen.V9.Domain.Rating
    , parentHeat : Evergreen.V9.Domain.Rating
    , parentPotential : Evergreen.V9.Domain.Rating
    , parentProposed : Bool
    , parentNotes : String
    , parentBefore : Maybe (List String)
    , request : Request
    , scheduling : Maybe ( Evergreen.V9.WorkPlan.Ref, String )
    , shifts : Dict.Dict String String
    }


type Msg
    = Tick Time.Posix
    | Navigate Int
    | PickDate String
    | Today
    | Scope Evergreen.V9.Calendar.Scope
    | Title String
    | SetDraftKind DraftKind
    | RelationSelectMsg Evergreen.V9.RelationSelect.Msg
    | ToggleUnscheduled
    | ToggleOverdue
    | JumpToOverdue String String Evergreen.V9.WorkDate.Day
    | Count String
    | Save
    | Resize Int Int
    | Viewport Browser.Dom.Viewport
    | ClickSlot Evergreen.V9.WorkPlan.Slot Anchor
    | ToggleBlocking
    | Menu String String Anchor
    | MenuBlock String
    | Focused (Result Browser.Dom.Error ())
    | CloseOverlay
    | Edit String
    | Cancel
    | Choose Drag
    | ScheduleWork String
    | StartDrag Drag
    | EndDrag
    | Drop Evergreen.V9.WorkPlan.Slot
    | MoveDate String
    | MoveTime String
    | Place
    | Unplace
    | Do Evergreen.V9.WorkPlan.Command
    | SendToBox Evergreen.V9.WorkPlan.Ref
    | Delete String
    | ToggleSlot Evergreen.V9.WorkPlan.Slot
    | ToggleDay
    | LunchStart String
    | LunchEnd String
    | SaveLunch
    | ShowListing Listing
    | FocusAt String
    | ToggleEditor
    | OpenMenu String String Anchor
    | ParentTitle String
    | ParentCategory Evergreen.V9.Domain.Category
    | ParentKind Evergreen.V9.Domain.Kind
    | ParentEase Evergreen.V9.Domain.Rating
    | ParentHeat Evergreen.V9.Domain.Rating
    | ParentPotential Evergreen.V9.Domain.Rating
    | ParentProposed Bool
    | ParentNotes String
    | CreateParent
    | Ignore
    | ActivityAction Evergreen.V9.ActivityUi.Msg
    | ScheduleCount String
    | SaveSchedule
    | CancelSchedule
    | WorkShift String String
    | ShiftWork String
