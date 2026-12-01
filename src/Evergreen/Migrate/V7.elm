module Evergreen.Migrate.V7 exposing (backendModel, backendMsg, frontendModel, frontendMsg, toBackend, toFrontend)

import Evergreen.V6.Types as Old
import Evergreen.V7.Types as New
import Lamdera.Migrations exposing (ModelMigration(..), MsgMigration(..))


-- This release intentionally starts empty, including sessions and browser state.


backendModel : Old.BackendModel -> ModelMigration New.BackendModel New.BackendMsg
backendModel _ =
    ModelReset


frontendModel : Old.FrontendModel -> ModelMigration New.FrontendModel New.FrontendMsg
frontendModel _ =
    ModelReset


-- Discard in-flight V6 messages so they cannot restore old data after the reset.


backendMsg : Old.BackendMsg -> MsgMigration New.BackendMsg New.BackendMsg
backendMsg _ =
    MsgOldValueIgnored


frontendMsg : Old.FrontendMsg -> MsgMigration New.FrontendMsg New.FrontendMsg
frontendMsg _ =
    MsgOldValueIgnored


toBackend : Old.ToBackend -> MsgMigration New.ToBackend New.BackendMsg
toBackend _ =
    MsgOldValueIgnored


toFrontend : Old.ToFrontend -> MsgMigration New.ToFrontend New.FrontendMsg
toFrontend _ =
    MsgOldValueIgnored
