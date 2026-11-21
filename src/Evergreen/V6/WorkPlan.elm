module Evergreen.V6.WorkPlan exposing (..)

import Dict
import Evergreen.V6.WorkDate


type Link
    = OpportunityLink String
    | ProcessLink String


type Status
    = Open
    | Finished
    | Deleted


type alias Slot =
    { day : Evergreen.V6.WorkDate.Day
    , index : Int
    }


type Color
    = VentexOpportunity
    | VentexResponsibility
    | ContractorOpportunity
    | ContractorResponsibility
    | ProcessColor


type alias Snapshot =
    { link : Link
    , title : String
    , color : Color
    }


type BlockState
    = Unscheduled
    | Scheduled Slot
    | Started Slot Snapshot
    | Realized Slot Snapshot


type alias Block =
    { id : String
    , state : BlockState
    }


type alias Work =
    { id : String
    , title : String
    , link : Link
    , status : Status
    , blocks : List Block
    , version : Int
    }


type alias Fields =
    { title : String
    , link : Link
    , count : Int
    }


type alias Ref =
    { id : String
    , version : Int
    }


type Edit
    = Create Fields
    | CreateAt Fields Slot
    | Update Ref String Link
    | Schedule Ref Slot
    | Move Ref String Slot
    | MoveToDate Ref String Evergreen.V6.WorkDate.Day
    | Unschedule Ref String
    | Delete Ref


type alias Proposal =
    { id : String
    , revision : Int
    , edits : List Edit
    , nextId : Int
    }


type alias Model =
    { works : Dict.Dict String Work
    , unavailable : Dict.Dict String (List Int)
    , lunch : Dict.Dict String (List Int)
    , proposals : Dict.Dict String Proposal
    , nextId : Int
    }


type Command
    = Apply Edit
    | Realize Ref String
    | Finish Ref
    | DeleteBlock Ref String
    | Unplan Ref
    | Reactivate Ref
    | Purge Ref
    | Extend Ref String
    | SetUnavailable Evergreen.V6.WorkDate.Day (List Int)
    | SetAvailability Evergreen.V6.WorkDate.Day (List Int) (List Edit)
    | SetLunch Evergreen.V6.WorkDate.Day Int Int
    | Propose (List Edit)
    | Accept String Int (List Edit)
    | Reject String
    | ScheduleNext Ref Int
