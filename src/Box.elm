module Box exposing (Msg(..), Scope(..), change, view)

import Dict
import Domain exposing (Board, Change(..), Location(..), Ref, SaveState(..))
import Html exposing (Html)
import Html.Attributes as A
import Html.Events as E


type Scope
    = OpportunityBox
    | PendingBox


type Msg
    = Opportunity Ref
    | Pending Ref
    | All Scope Int


change : Msg -> Maybe Change
change msg =
    Just
        (case msg of
            Opportunity reference ->
                ReactivateOpportunity reference

            Pending reference ->
                ReactivatePending reference

            All OpportunityBox revision ->
                ReactivateOpportunityBox revision

            All PendingBox revision ->
                ReactivatePendingBox revision
        )


view : Scope -> SaveState -> Board -> Html Msg
view scope state board =
    let
        opportunities =
            Dict.values board.opportunities
                |> List.filter (\item -> item.location == InBox)
                |> List.sortBy (\item -> ( item.createdAt, item.id ))

        pending =
            Dict.values board.pending |> List.filter (\item -> item.location == InBox) |> List.sortBy .position

        rows =
            case scope of
                OpportunityBox ->
                    List.map
                        (\item -> row state (Domain.kindLabel item.fields.kind ++ " · " ++ Domain.categoryLabel item.fields.category) item.fields.title (Opportunity (Domain.ref item)))
                        opportunities

                PendingBox ->
                    List.map
                        (\item -> row state ("Pendiente · " ++ Domain.ownerLabel item.fields.owner) (Domain.pendingTitle item.fields.content) (Pending (Domain.ref item)))
                        pending
    in
    Html.div [ A.class "space-y-4", A.attribute "aria-label" "Box de esta sección" ]
        [ Html.p [ A.class "text-sm text-slate-600" ] [ Html.text "En espera. Conservan sus datos y su estado. Reactiva un elemento para editarlo o completarlo." ]
        , if List.isEmpty rows then
            Html.p [ A.class "text-base text-slate-500" ] [ Html.text "Box está vacío en esta sección." ]

          else
            Html.div [ A.class "space-y-4" ]
                [ action state (All scope board.revision) "Reactivar todos"
                , Html.ul [ A.class "grid gap-3 md:grid-cols-2" ] rows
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
