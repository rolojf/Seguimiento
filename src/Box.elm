module Box exposing (Msg(..), change, view)

import Dict
import Domain exposing (Board, Change(..), Location(..), Ref, SaveState(..))
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E


type Msg
    = Toggle
    | Opportunity Ref
    | Pending Ref
    | All Int


change : Msg -> Maybe Change
change msg =
    case msg of
        Toggle ->
            Nothing

        Opportunity reference ->
            Just (ReactivateOpportunity reference)

        Pending reference ->
            Just (ReactivatePending reference)

        All revision ->
            Just (ReactivateAll revision)


view : Bool -> SaveState -> Board -> Html Msg
view expanded state board =
    let
        opportunities =
            Dict.values board.opportunities |> List.filter (\item -> item.location == InBox)

        pending =
            Dict.values board.pending |> List.filter (\item -> item.location == InBox) |> List.sortBy .position

        count =
            List.length opportunities + List.length pending
    in
    Html.section [ A.class "rounded-xl border border-slate-200 bg-white p-4", A.attribute "aria-label" "Box" ]
        [ Html.button
            [ A.type_ "button"
            , E.onClick Toggle
            , A.attribute "aria-expanded"
                (if expanded then
                    "true"

                 else
                    "false"
                )
            , A.attribute "aria-controls" "box-items"
            , A.disabled (state == Saving)
            , A.class "font-semibold text-slate-900"
            ]
            [ Html.text ("▣ Box (" ++ String.fromInt count ++ ")") ]
        , Html.div [ A.id "box-items", A.hidden (not expanded), A.class "mt-4 space-y-4" ]
            [ Html.p [ A.class "text-sm text-slate-600" ] [ Html.text "En espera. Conservan sus datos y su estado; solo vuelven al tablero al reactivarlos." ]
            , if count == 0 then
                Html.p [ A.class "text-base text-slate-500" ] [ Html.text "Box está vacío." ]

              else
                Html.div [ A.class "space-y-4" ]
                    [ action state (All board.revision) "Reactivar todos"
                    , Html.ul [ A.class "grid gap-3 md:grid-cols-2" ]
                        (List.map
                            (\item -> row state (Domain.kindLabel item.fields.kind ++ " · " ++ Domain.categoryLabel item.fields.category) item.fields.title (Opportunity (Domain.ref item)))
                            opportunities
                            ++ List.map
                                (\item -> row state ("Pendiente · " ++ Domain.ownerLabel item.fields.owner) (Domain.pendingTitle item.fields.content) (Pending (Domain.ref item)))
                                pending
                        )
                    ]
            ]
        ]


row : SaveState -> String -> String -> Msg -> Html Msg
row state kind title msg =
    Html.li [ A.class "min-w-0 rounded-lg border border-slate-200 p-3" ]
        [ Html.p [ A.class "text-sm text-slate-500" ] [ Html.text kind ]
        , Html.p [ A.class "my-2 break-words font-medium text-slate-900", A.style "overflow-wrap" "anywhere" ] [ Html.text title ]
        , action state msg ("Reactivar: " ++ title)
        ]


action : SaveState -> Msg -> String -> Html Msg
action state msg label =
    Html.button [ A.type_ "button", A.disabled (state == Saving), E.onClick msg, A.attribute "aria-label" label, A.class "rounded-lg border border-slate-300 px-3 py-2 text-sm text-slate-700 disabled:opacity-50" ]
        [ Html.text
            (if String.startsWith "Reactivar: " label then
                "Reactivar"

             else
                label
            )
        ]
