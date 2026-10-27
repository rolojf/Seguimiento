module Evergreen.V3.Types exposing (..)

import Browser
import Browser.Navigation
import Dict
import Evergreen.V3.BoardApi
import Evergreen.V3.Dashboard
import Evergreen.V3.Domain
import File
import Lamdera
import Time
import Url


type alias LoginForm =
    { username : String
    , password : String
    , error : Maybe String
    }


type alias PrivateData =
    { user : Evergreen.V3.Domain.User
    , board : Evergreen.V3.Domain.Board
    }


type Work
    = ChangeRequest Int
    | ImportRequest Int
    | ExportRequest Int


type alias ActiveSession =
    { data : PrivateData
    , dashboard : Evergreen.V3.Dashboard.Model
    , work : Maybe Work
    }


type LoginState
    = CheckingSession
    | SignedOut LoginForm
    | SigningIn String
    | SignedIn ActiveSession
    | SigningOut


type Theme
    = SystemTheme
    | LightTheme
    | DarkTheme


type alias FrontendModel =
    { key : Browser.Navigation.Key
    , login : LoginState
    , nextRequest : Int
    , theme : Theme
    }


type alias Session =
    { user : Evergreen.V3.Domain.User
    , keyHash : String
    }


type alias BackendModel =
    { board : Evergreen.V3.Domain.Board
    , archive : Evergreen.V3.Domain.Archive
    , sessions : Dict.Dict Lamdera.SessionId Session
    , clients : Dict.Dict Lamdera.ClientId Lamdera.SessionId
    }


type FrontendMsg
    = UrlRequested Browser.UrlRequest
    | UrlChanged Url.Url
    | UsernameChanged String
    | PasswordChanged String
    | SignIn
    | SignOut
    | ThemeChanged Theme
    | BoardMsg Evergreen.V3.Dashboard.Msg
    | ImportBackup
    | BackupSelected Int File.File
    | BackupLoaded Int String
    | ExportBackup


type ToBackend
    = LogIn String String
    | LogOut
    | ChangeBoard Int Evergreen.V3.Domain.Change
    | ImportBoard Int String
    | ExportBoard Int


type BackendMsg
    = OnConnect Lamdera.SessionId Lamdera.ClientId
    | OnDisconnect Lamdera.SessionId Lamdera.ClientId
    | ApplyChange Lamdera.SessionId Lamdera.ClientId Session Int Evergreen.V3.Domain.Change Time.Posix
    | ApplyApiWrite String Evergreen.V3.BoardApi.WriteRequest Time.Posix
    | ApplyImport Lamdera.SessionId Lamdera.ClientId Session Int String
    | PrepareExport Lamdera.SessionId Lamdera.ClientId Session Int Time.Posix


type ToFrontend
    = SessionStatus (Maybe PrivateData)
    | LoginRejected
    | BoardChanged Evergreen.V3.Domain.Board
    | ChangeResult Int (Result String Evergreen.V3.Domain.Board)
    | ExportReady Int String
