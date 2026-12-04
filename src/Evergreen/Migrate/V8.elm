module Evergreen.Migrate.V8 exposing (backendModel, backendMsg, frontendModel, frontendMsg, toBackend, toFrontend)

import Evergreen.V7.Types
import Evergreen.V8.Types
import Lamdera.Migrations exposing (ModelMigration(..), MsgMigration(..))



-- V8 changes UI state and commands, but not the persisted backend schema.
-- Preserve the entire board, archive, sessions, clients and clock unchanged.


backendModel : Evergreen.V7.Types.BackendModel -> ModelMigration Evergreen.V8.Types.BackendModel Evergreen.V8.Types.BackendMsg
backendModel _ =
    ModelUnchanged



-- Reopen the UI cleanly rather than replaying old V7 drafts against the new
-- RelationSelect pickers, inline work form, and toast state. Keep theme and key.


frontendModel : Evergreen.V7.Types.FrontendModel -> ModelMigration Evergreen.V8.Types.FrontendModel Evergreen.V8.Types.FrontendMsg
frontendModel old =
    ModelMigrated
        ( { key = old.key
          , login = Evergreen.V8.Types.SignedOut { username = "", password = "", error = Just "La aplicación se actualizó. Vuelve a entrar." }
          , nextRequest = old.nextRequest + 1
          , theme = theme old.theme
          }
        , Cmd.none
        )


frontendMsg : Evergreen.V7.Types.FrontendMsg -> MsgMigration Evergreen.V8.Types.FrontendMsg Evergreen.V8.Types.FrontendMsg
frontendMsg _ =
    MsgOldValueIgnored


toBackend : Evergreen.V7.Types.ToBackend -> MsgMigration Evergreen.V8.Types.ToBackend Evergreen.V8.Types.BackendMsg
toBackend _ =
    MsgOldValueIgnored


backendMsg : Evergreen.V7.Types.BackendMsg -> MsgMigration Evergreen.V8.Types.BackendMsg Evergreen.V8.Types.BackendMsg
backendMsg _ =
    MsgOldValueIgnored



-- Ignore old replies too: their request IDs belong to the discarded UI state.


toFrontend : Evergreen.V7.Types.ToFrontend -> MsgMigration Evergreen.V8.Types.ToFrontend Evergreen.V8.Types.FrontendMsg
toFrontend _ =
    MsgOldValueIgnored


theme : Evergreen.V7.Types.Theme -> Evergreen.V8.Types.Theme
theme old =
    case old of
        Evergreen.V7.Types.SystemTheme ->
            Evergreen.V8.Types.SystemTheme

        Evergreen.V7.Types.LightTheme ->
            Evergreen.V8.Types.LightTheme

        Evergreen.V7.Types.DarkTheme ->
            Evergreen.V8.Types.DarkTheme
