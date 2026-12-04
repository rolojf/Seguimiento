module Evergreen.V8.ActivityUi exposing (..)

import Evergreen.V8.Domain
import Evergreen.V8.RelationSelect


type Dialog
    = Closed
    | Requirements Evergreen.V8.Domain.ActivityTarget (List Evergreen.V8.Domain.ActivityRef)
    | Conversion Evergreen.V8.Domain.Ref String String
    | Review Int Evergreen.V8.Domain.Change Evergreen.V8.Domain.Impact


type alias Model =
    { dialog : Dialog
    , drag : Maybe ( Evergreen.V8.Domain.ActivityRef, Int )
    , error : Maybe String
    , relationSelect : Evergreen.V8.RelationSelect.Model
    }


type Msg
    = Open Evergreen.V8.Domain.ActivityRef
    | Toggle Evergreen.V8.Domain.ActivityRef Bool
    | Save
    | BeginDrag Evergreen.V8.Domain.ActivityRef
    | EndDrag
    | DropOn Evergreen.V8.Domain.ActivityRef
    | ToWork
    | ToPending
    | RelationSelectMsg Evergreen.V8.RelationSelect.Msg
    | Count String
    | Confirm
    | Cancel
    | Noop
    | Focus String
