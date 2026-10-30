module Evergreen.V4.WorkApi exposing (..)

import Evergreen.V4.WorkDate as WorkDate


type alias Query =
    { id : Maybe String, start : Maybe WorkDate.Day, end : Maybe WorkDate.Day, state : String, offset : Int, limit : Int, revision : Maybe Int }
