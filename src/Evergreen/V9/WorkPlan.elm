module Evergreen.V9.WorkPlan exposing (..)

import Dict
import Evergreen.V9.WorkDate


type Link
    = OpportunityLink String
    | ProcessLink String


type alias Slot =
    { day : Evergreen.V9.WorkDate.Day
    , index : Int
    }


type Color
    = AppointmentColor
    | VentexOpportunity
    | VentexResponsibility
    | ContractorOpportunity
    | ContractorResponsibility
    | PersonalOpportunity
    | PersonalResponsibility
    | ProcessColor


type alias History =
    { link : Maybe Link
    , title : String
    , color : Color
    }


type BlockState
    = Unscheduled
    | Scheduled Slot
    | Started Slot History
    | Realized Slot History


type alias Block =
    { id : String
    , state : BlockState
    }


type alias Agenda =
    { unavailable : Dict.Dict String (List Int)
    , lunch : Dict.Dict String (List Int)
    , nextId : Int
    }


type alias Ref =
    { id : String
    , version : Int
    }


type alias Fields =
    { title : String
    , link : Link
    , count : Int
    }


type Edit
    = Create Fields
    | CreateAt Fields Slot
    | Update Ref String Link
    | Schedule Ref Slot
    | Move Ref String Slot
    | MoveToDate Ref String Evergreen.V9.WorkDate.Day
    | Unschedule Ref String
    | Delete Ref


type alias AppointmentFields =
    { title : String
    , link : Maybe Link
    , count : Int
    }


type Operation
    = OpEdit Edit
    | OpCreateAppointment AppointmentFields (Maybe Slot)
    | OpUpdate Ref String (Maybe Link)
    | OpUpdateAppointment Ref String (Maybe Link)
    | OpScheduleNext Ref Int
    | OpUnplan Ref
    | OpFinish Ref


type Command
    = Apply Edit
    | ApplyOperations (List Operation)
    | CreateAppointment AppointmentFields (Maybe Slot)
    | UpdateAppointment Ref String (Maybe Link)
    | ConfirmWork Ref
    | Realize Ref String
    | Finish Ref
    | DeleteBlock Ref String
    | Unplan Ref
    | Reactivate Ref
    | Purge Ref
    | Extend Ref String
    | SetUnavailable Evergreen.V9.WorkDate.Day (List Int)
    | SetAvailability Evergreen.V9.WorkDate.Day (List Int) (List Edit)
    | SetLunch Evergreen.V9.WorkDate.Day Int Int
    | ScheduleNext Ref Int
