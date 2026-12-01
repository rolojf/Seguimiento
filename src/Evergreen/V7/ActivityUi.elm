module Evergreen.V7.ActivityUi exposing (..)

import Evergreen.V7.Domain


type Dialog
    = Closed
    | Requirements Evergreen.V7.Domain.ActivityTarget (List Evergreen.V7.Domain.ActivityRef)
    | Conversion Evergreen.V7.Domain.Ref String String
    | Review Int Evergreen.V7.Domain.Change Evergreen.V7.Domain.Impact


type alias Model =
    { dialog : Dialog
    , drag : Maybe ( Evergreen.V7.Domain.ActivityRef, Int )
    , error : Maybe String
    }


type Msg
    = Open Evergreen.V7.Domain.ActivityRef
    | Toggle Evergreen.V7.Domain.ActivityRef Bool
    | Save
    | BeginDrag Evergreen.V7.Domain.ActivityRef
    | EndDrag
    | DropOn Evergreen.V7.Domain.ActivityRef
    | ToWork
    | ToPending
    | Relation String
    | Count String
    | Confirm
    | Cancel
    | Noop
    | Focus String
