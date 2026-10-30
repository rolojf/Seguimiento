module Evergreen.V4.DeepWork exposing (..)

import Browser.Dom
import Evergreen.V4.Calendar
import Evergreen.V4.Domain
import Evergreen.V4.WorkDate
import Evergreen.V4.WorkPlan
import Time


type alias Anchor =
    { x : Float
    , y : Float
    }


type DraftMode
    = NewWork
    | EditWork Evergreen.V4.WorkPlan.Ref
    | AtSlot Evergreen.V4.WorkPlan.Slot Anchor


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
    , moves : List Evergreen.V4.WorkPlan.Edit
    , work : String
    , block : String
    , day : String
    , time : String
    }


type Request
    = Idle
    | SavingWork
    | SavingParent


type alias Model =
    { day : Evergreen.V4.WorkDate.Day
    , clock : Maybe Int
    , scope : Evergreen.V4.Calendar.Scope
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
    , showHistory : Bool
    , parentTitle : String
    , parentCategory : Evergreen.V4.Domain.Category
    , parentKind : Evergreen.V4.Domain.Kind
    , parentBefore : Maybe (List String)
    , request : Request
    }


type Msg
    = Tick Time.Posix
    | Navigate Int
    | PickDate String
    | Today
    | Scope Evergreen.V4.Calendar.Scope
    | Title String
    | Link String
    | Count String
    | Save
    | Resize Int Int
    | Viewport Browser.Dom.Viewport
    | ClickSlot Evergreen.V4.WorkPlan.Slot Anchor
    | ToggleBlocking
    | Menu String String Anchor
    | MenuBlock String
    | Focused (Result Browser.Dom.Error ())
    | CloseOverlay
    | Edit String
    | Cancel
    | Choose Drag
    | StartDrag Drag
    | EndDrag
    | Drop Evergreen.V4.WorkPlan.Slot
    | MoveDate String
    | MoveTime String
    | Place
    | Unplace
    | Do Evergreen.V4.WorkPlan.Command
    | Delete String
    | ToggleSlot Evergreen.V4.WorkPlan.Slot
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
    | History
    | ParentTitle String
    | ParentCategory Evergreen.V4.Domain.Category
    | ParentKind Evergreen.V4.Domain.Kind
    | CreateParent
    | Ignore
