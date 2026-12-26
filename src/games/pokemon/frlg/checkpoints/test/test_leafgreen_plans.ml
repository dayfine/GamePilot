(* Dex Collection's plans for LeafGreen's exclusives: a trip that flies starts
   with the Fly, so a party with no flier fails before it leaves, and the
   pre-flight asks for every field move the trip uses. The routes themselves are
   walked on the sim (walk_plans.ml). *)

open OUnit2
open Matchers
open Frlg_checkpoints

let plans = "../../programs/dex_collection/plans/"
let load id = Result.get_ok (Plan_file.load (plans ^ id ^ ".plan.json"))
let stocks = Result.get_ok (Frlg_actions.Mart_plan.load ())

let leafgreen =
  Result.get_ok
    (Run_options.check
       [ Frlg_actions.Census_ledger.game_declared ]
       [ ("game", "leafgreen") ])

let field_moves id =
  Preflight.needs ~options:leafgreen stocks ~before:None (load id)
  |> Result.get_ok
  |> List.filter_map (function
       | Need.Knows_move { move; _ } -> Some move
       | _ -> None)
  |> List.sort_uniq String.compare

let first_way id =
  match (load id).checkpoint.events with first :: _ -> first.way | [] -> None

let moves_are moves = equal_to ~printer:(String.concat ", ") moves

let trip (id, moves) =
  [
    ( id ^ " starts with a Fly" >:: fun _ ->
      assert_that (first_way id) (is_some_and (equal_to ~printer:Fun.id "fly"))
    );
    ( id ^ " needs its field moves" >:: fun _ ->
      assert_that (field_moves id) (moves_are moves) );
  ]

let () =
  run_test_tt_main
    ("leafgreen_plans"
    >::: List.concat_map trip
           [
             ("26-0-pinsir-to-counter", [ "fly" ]);
             ("72-sandshrew", [ "fly" ]);
             ("73-vulpix", [ "fly" ]);
             ("74-bellsprout", [ "fly" ]);
             ("75-slowpoke", [ "fly"; "surf" ]);
             ("76-staryu", [ "fly" ]);
             ("77-magmar", [ "fly"; "strength"; "surf" ]);
           ])
