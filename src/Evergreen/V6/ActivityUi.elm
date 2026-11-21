module Evergreen.V6.ActivityUi exposing (..)

import Evergreen.V6.Domain


type Dialog
    = Closed
    | Requirements Evergreen.V6.Domain.ActivityTarget (List Evergreen.V6.Domain.ActivityRef)
    | Conversion Evergreen.V6.Domain.Ref String String String
    | Review Int Evergreen.V6.Domain.Change Evergreen.V6.Domain.Impact


type alias Model =
    { dialog : Dialog
    , drag : Maybe ( Evergreen.V6.Domain.ActivityRef, Int )
    , error : Maybe String
    }


type Msg
    = Open Evergreen.V6.Domain.ActivityRef
    | Toggle Evergreen.V6.Domain.ActivityRef Bool
    | Save
    | BeginDrag Evergreen.V6.Domain.ActivityRef
    | EndDrag
    | DropOn Evergreen.V6.Domain.ActivityRef
    | ToWork
    | ToPending
    | Title String
    | Relation String
    | Count String
    | Confirm
    | Cancel
    | Noop
    | Focus String
