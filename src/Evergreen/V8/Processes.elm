module Evergreen.V8.Processes exposing (..)

import Evergreen.V8.Domain


type alias ProcessDraft =
    { client : String
    , templateId : String
    , startDate : String
    , context : String
    }


type alias TemplateDraft =
    { target : Evergreen.V8.Domain.Target
    , name : String
    , tasks : List Evergreen.V8.Domain.TemplateTask
    , nextStep : Int
    }


type TemplateView
    = ListingTemplates
    | EditingTemplate TemplateDraft
    | DeletingTemplate Evergreen.V8.Domain.Ref String


type Editor
    = Browsing
    | Creating ProcessDraft
    | Templates TemplateView
    | Completing Evergreen.V8.Domain.Ref String
    | Purging Evergreen.V8.Domain.Ref String


type Model
    = Model
        { editor : Editor
        , error : String
        , filter : Evergreen.V8.Domain.ProcessStatus
        , focus : Maybe String
        }


type ProcessField
    = ClientField
    | TemplateField
    | StartDateField
    | ContextField


type Msg
    = AddProcess
    | Cancel
    | EditProcess ProcessField String
    | Create
    | SelectFilter Evergreen.V8.Domain.ProcessStatus
    | SelectProcess String
    | AskComplete Evergreen.V8.Domain.Ref String
    | AskPurge Evergreen.V8.Domain.Ref String
    | OpenTemplates
    | CloseTemplates
    | AddTemplate
    | EditTemplate Evergreen.V8.Domain.ProcessTemplate
    | BackToTemplates
    | TemplateName String
    | AddTemplateTask
    | RemoveTemplateTask String
    | MoveTemplateTask String Int
    | TemplateTaskTitle String String
    | TemplateTaskOwner String Evergreen.V8.Domain.Owner
    | ToggleTemplateReq String String Bool
    | SaveTemplate
    | AskDeleteTemplate Evergreen.V8.Domain.Ref String
    | ConfirmAction
    | CloseDialog
    | FocusAt String
    | FocusNext
    | FocusedElement
