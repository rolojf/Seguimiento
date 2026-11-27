module MigrateActivities exposing (main)

import Backup
import Browser
import File exposing (File)
import File.Download
import File.Select
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E
import Task


type Model
    = Waiting
    | Reading
    | Ready String
    | Rejected String


type Msg
    = Choose
    | Selected File
    | Loaded String
    | Download


main : Program () Model Msg
main =
    Browser.element
        { init = \() -> ( Waiting, Cmd.none )
        , update = update
        , subscriptions = \_ -> Sub.none
        , view = view
        }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        Choose ->
            ( model, File.Select.file [ "application/json", ".json" ] Selected )

        Selected file ->
            ( Reading, Task.perform Loaded (File.toString file) )

        Loaded source ->
            ( case Backup.migrateLegacy source of
                Ok converted ->
                    Ready converted

                Err error ->
                    Rejected error
            , Cmd.none
            )

        Download ->
            case model of
                Ready converted ->
                    ( model, File.Download.string "seguimiento-migrado-v9.json" "application/json" converted )

                _ ->
                    ( model, Cmd.none )


view : Model -> Html Msg
view model =
    Html.main_ []
        [ Html.h1 [] [ Html.text "Preparar la migración de actividades" ]
        , Html.p [] [ Html.text "Esta página no se conecta al tablero ni modifica el archivo seleccionado." ]
        , Html.p [] [ Html.text "El archivo nuevo no tendrá los pendientes, trabajos, bloques, propuestas ni requisitos de la copia original. Conserva el archivo original para recuperar esos datos." ]
        , Html.button [ A.type_ "button", E.onClick Choose, A.disabled (model == Reading) ] [ Html.text "Abrir respaldo anterior" ]
        , case model of
            Waiting ->
                Html.text ""

            Reading ->
                Html.p [] [ Html.text "Leyendo el archivo…" ]

            Ready _ ->
                Html.p [] [ Html.button [ A.type_ "button", E.onClick Download ] [ Html.text "Descargar copia migrada" ] ]

            Rejected message ->
                Html.p [ A.attribute "role" "alert" ] [ Html.text message ]
        ]
