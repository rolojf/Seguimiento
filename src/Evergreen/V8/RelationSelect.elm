module Evergreen.V8.RelationSelect exposing (..)


type alias Model =
    { open : Bool
    , query : String
    , highlighted : Int
    , pendingFocus : Maybe String
    }


type Msg
    = Toggle String
    | Input String String
    | KeyDown String String
    | Choose String String
    | Hover Int
    | Close String
    | Blurred
    | FocusInput String
    | Focused
