module Evergreen.V7.Types exposing (..)

import Browser
import Browser.Navigation
import Dict
import Evergreen.V7.BoardApi
import Evergreen.V7.Dashboard
import Evergreen.V7.Domain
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
    { user : Evergreen.V7.Domain.User
    , board : Evergreen.V7.Domain.Board
    }


type Work
    = ChangeRequest Int
    | ImportRequest Int
    | ExportRequest Int


type alias ImportSummary =
    { opportunities : Int
    , pending : Int
    , processes : Int
    , works : Int
    }


type alias ImportDraft =
    { fileName : String
    , source : String
    , summary : ImportSummary
    }


type ImportDialog
    = ConfirmingImport ImportDraft
    | ImportSucceeded ImportSummary
    | ImportFailed String


type alias ActiveSession =
    { data : PrivateData
    , dashboard : Evergreen.V7.Dashboard.Model
    , work : Maybe Work
    , importDialog : Maybe ImportDialog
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
    { user : Evergreen.V7.Domain.User
    , keyHash : String
    }


type alias BackendModel =
    { board : Evergreen.V7.Domain.Board
    , archive : Evergreen.V7.Domain.Archive
    , sessions : Dict.Dict Lamdera.SessionId Session
    , clients : Dict.Dict Lamdera.ClientId Lamdera.SessionId
    , clock : Maybe Int
    }


type FrontendMsg
    = UrlRequested Browser.UrlRequest
    | UrlChanged Url.Url
    | UsernameChanged String
    | PasswordChanged String
    | SignIn
    | SignOut
    | ThemeChanged Theme
    | BoardMsg Evergreen.V7.Dashboard.Msg
    | ImportBackup
    | BackupSelected Int File.File
    | BackupLoaded Int String String
    | ConfirmImport
    | CancelImport
    | DismissImportResult
    | FocusImport String
    | Noop
    | ExportBackup


type ToBackend
    = LogIn String String
    | LogOut
    | ChangeBoard Int Evergreen.V7.Domain.Change
    | ImportBoard Int String
    | ExportBoard Int


type BackendMsg
    = OnConnect Lamdera.SessionId Lamdera.ClientId
    | OnDisconnect Lamdera.SessionId Lamdera.ClientId
    | SyncClock Time.Posix
    | ApplyChange Lamdera.SessionId Lamdera.ClientId Session Int Evergreen.V7.Domain.Change Time.Posix
    | ApplyApiWrite String Evergreen.V7.BoardApi.WriteRequest Time.Posix
    | ApplyImport Lamdera.SessionId Lamdera.ClientId Session Int String
    | PrepareExport Lamdera.SessionId Lamdera.ClientId Session Int Time.Posix


type ToFrontend
    = SessionStatus (Maybe PrivateData)
    | LoginRejected
    | BoardChanged Evergreen.V7.Domain.Board
    | ChangeResult Int (Result String Evergreen.V7.Domain.Board)
    | ExportReady Int String
