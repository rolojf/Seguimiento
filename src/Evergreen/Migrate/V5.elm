module Evergreen.Migrate.V5 exposing (backendModel, backendMsg, frontendModel, frontendMsg, toBackend, toFrontend)

import Evergreen.V4.Types
import Evergreen.V5.Types
import Lamdera.Migrations exposing (ModelMigration(..), MsgMigration(..))



-- V5 changes UI state and commands, but not the persisted backend schema.
-- Preserve the entire board, archive, sessions and client mappings unchanged.


backendModel : Evergreen.V4.Types.BackendModel -> ModelMigration Evergreen.V5.Types.BackendModel Evergreen.V5.Types.BackendMsg
backendModel _ =
    ModelUnchanged



-- Reopen the UI rather than replaying old drafts or completion timers against
-- the new dialogs and permissions. Keep theme and request IDs across login.


frontendModel : Evergreen.V4.Types.FrontendModel -> ModelMigration Evergreen.V5.Types.FrontendModel Evergreen.V5.Types.FrontendMsg
frontendModel old =
    ModelMigrated
        ( { key = old.key
          , login = Evergreen.V5.Types.SignedOut { username = "", password = "", error = Just "La aplicación se actualizó. Vuelve a entrar." }
          , nextRequest = old.nextRequest + 1
          , theme = theme old.theme
          }
        , Cmd.none
        )


frontendMsg : Evergreen.V4.Types.FrontendMsg -> MsgMigration Evergreen.V5.Types.FrontendMsg Evergreen.V5.Types.FrontendMsg
frontendMsg _ =
    MsgOldValueIgnored


toBackend : Evergreen.V4.Types.ToBackend -> MsgMigration Evergreen.V5.Types.ToBackend Evergreen.V5.Types.BackendMsg
toBackend _ =
    MsgOldValueIgnored


backendMsg : Evergreen.V4.Types.BackendMsg -> MsgMigration Evergreen.V5.Types.BackendMsg Evergreen.V5.Types.BackendMsg
backendMsg _ =
    MsgOldValueIgnored



-- Ignore old replies too: their request IDs belong to the discarded UI state.


toFrontend : Evergreen.V4.Types.ToFrontend -> MsgMigration Evergreen.V5.Types.ToFrontend Evergreen.V5.Types.FrontendMsg
toFrontend _ =
    MsgOldValueIgnored


theme : Evergreen.V4.Types.Theme -> Evergreen.V5.Types.Theme
theme old =
    case old of
        Evergreen.V4.Types.SystemTheme ->
            Evergreen.V5.Types.SystemTheme

        Evergreen.V4.Types.LightTheme ->
            Evergreen.V5.Types.LightTheme

        Evergreen.V4.Types.DarkTheme ->
            Evergreen.V5.Types.DarkTheme
