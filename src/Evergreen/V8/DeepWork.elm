module Evergreen.V8.DeepWork exposing (..)

import Browser.Dom
import Dict
import Evergreen.V8.ActivityUi
import Evergreen.V8.Calendar
import Evergreen.V8.Domain
import Evergreen.V8.RelationSelect
import Evergreen.V8.WorkDate
import Evergreen.V8.WorkPlan
import Time


type alias Anchor =
    { x : Float
    , y : Float
    }


type DraftMode
    = ClosedEditor
    | NewWork
    | EditWork Evergreen.V8.WorkPlan.Ref
    | AtSlot Evergreen.V8.WorkPlan.Slot Anchor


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
    { day : Evergreen.V8.WorkDate.Day
    , clock : Maybe Int
    , scope : Evergreen.V8.Calendar.Scope
    , title : String
    , link : String
    , count : String
    , unscheduledOpen : Bool
    , relationSelect : Evergreen.V8.RelationSelect.Model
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
    , parentCategory : Evergreen.V8.Domain.Category
    , parentKind : Evergreen.V8.Domain.Kind
    , parentBefore : Maybe (List String)
    , request : Request
    , scheduling : Maybe ( Evergreen.V8.WorkPlan.Ref, String )
    , shifts : Dict.Dict String String
    }


type Msg
    = Tick Time.Posix
    | Navigate Int
    | PickDate String
    | Today
    | Scope Evergreen.V8.Calendar.Scope
    | Title String
    | SetDraftKind DraftKind
    | RelationSelectMsg Evergreen.V8.RelationSelect.Msg
    | ToggleUnscheduled
    | Count String
    | Save
    | Resize Int Int
    | Viewport Browser.Dom.Viewport
    | ClickSlot Evergreen.V8.WorkPlan.Slot Anchor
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
    | Drop Evergreen.V8.WorkPlan.Slot
    | MoveDate String
    | MoveTime String
    | Place
    | Unplace
    | Do Evergreen.V8.WorkPlan.Command
    | Delete String
    | ToggleSlot Evergreen.V8.WorkPlan.Slot
    | ToggleDay
    | LunchStart String
    | LunchEnd String
    | SaveLunch
    | ShowListing Listing
    | FocusAt String
    | ToggleEditor
    | OpenMenu String String Anchor
    | ParentTitle String
    | ParentCategory Evergreen.V8.Domain.Category
    | ParentKind Evergreen.V8.Domain.Kind
    | CreateParent
    | Ignore
    | ActivityAction Evergreen.V8.ActivityUi.Msg
    | ScheduleCount String
    | SaveSchedule
    | CancelSchedule
    | WorkShift String String
    | ShiftWork String
