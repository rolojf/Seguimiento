module Evergreen.V9.ActivityUi exposing (..)

import Evergreen.V9.Domain
import Evergreen.V9.RelationSelect


type Dialog
    = Closed
    | Requirements Evergreen.V9.Domain.ActivityTarget (List Evergreen.V9.Domain.ActivityRef)
    | Conversion Evergreen.V9.Domain.Ref String String
    | Review Int Evergreen.V9.Domain.Change Evergreen.V9.Domain.Impact


type alias Model =
    { dialog : Dialog
    , drag : Maybe ( Evergreen.V9.Domain.ActivityRef, Int )
    , error : Maybe String
    , relationSelect : Evergreen.V9.RelationSelect.Model
    }


type Msg
    = Open Evergreen.V9.Domain.ActivityRef
    | Toggle Evergreen.V9.Domain.ActivityRef Bool
    | Save
    | BeginDrag Evergreen.V9.Domain.ActivityRef
    | EndDrag
    | DropOn Evergreen.V9.Domain.ActivityRef
    | ToWork
    | ToPending
    | RelationSelectMsg Evergreen.V9.RelationSelect.Msg
    | Count String
    | Confirm
    | Cancel
    | Noop
    | Focus String
