module Evergreen.V6.DeepWork exposing (..)

import Browser.Dom
import Dict
import Evergreen.V6.ActivityUi
import Evergreen.V6.Calendar
import Evergreen.V6.Domain
import Evergreen.V6.WorkDate
import Evergreen.V6.WorkPlan
import Time


type alias Anchor =
    { x : Float
    , y : Float
    }


type DraftMode
    = ClosedEditor
    | NewWork
    | EditWork Evergreen.V6.WorkPlan.Ref
    | AtSlot Evergreen.V6.WorkPlan.Slot Anchor


type alias BlockMenu =
    { work : String
    , block : String
    , selected : String
    , anchor : Anchor
    }


type Drag
    = WholeWork String
    | OneBlock String String


type alias Review =
    { id : String
    , revision : Int
    , moves : List Evergreen.V6.WorkPlan.Edit
    , work : String
    , block : String
    , day : String
    , time : String
    }


type Listing
    = NoListing
    | OpenWorks
    | ArchivedWorks


type Request
    = Idle
    | SavingWork
    | SavingParent


type alias Model =
    { day : Evergreen.V6.WorkDate.Day
    , clock : Maybe Int
    , scope : Evergreen.V6.Calendar.Scope
    , title : String
    , link : String
    , count : String
    , editor : DraftMode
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
    , review : Maybe Review
    , error : Maybe String
    , listing : Listing
    , parentTitle : String
    , parentCategory : Evergreen.V6.Domain.Category
    , parentKind : Evergreen.V6.Domain.Kind
    , parentBefore : Maybe (List String)
    , request : Request
    , scheduling : Maybe ( Evergreen.V6.WorkPlan.Ref, String )
    , shifts : Dict.Dict String String
    }


type Msg
    = Tick Time.Posix
    | Navigate Int
    | PickDate String
    | Today
    | Scope Evergreen.V6.Calendar.Scope
    | Title String
    | Link String
    | Count String
    | Save
    | Resize Int Int
    | Viewport Browser.Dom.Viewport
    | ClickSlot Evergreen.V6.WorkPlan.Slot Anchor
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
    | Drop Evergreen.V6.WorkPlan.Slot
    | MoveDate String
    | MoveTime String
    | Place
    | Unplace
    | Do Evergreen.V6.WorkPlan.Command
    | Delete String
    | ToggleSlot Evergreen.V6.WorkPlan.Slot
    | ToggleDay
    | LunchStart String
    | LunchEnd String
    | SaveLunch
    | ReviewProposal String
    | ReviewWork String
    | ReviewBlock String
    | ReviewDate String
    | ReviewTime String
    | AddResolution
    | ClearResolutions
    | Accept
    | Reject String
    | ShowListing Listing
    | FocusAt String
    | ToggleEditor
    | OpenMenu String String Anchor
    | ParentTitle String
    | ParentCategory Evergreen.V6.Domain.Category
    | ParentKind Evergreen.V6.Domain.Kind
    | CreateParent
    | Ignore
    | ActivityAction Evergreen.V6.ActivityUi.Msg
    | ScheduleCount String
    | SaveSchedule
    | CancelSchedule
    | WorkShift String String
    | ShiftWork String
