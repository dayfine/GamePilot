(* A roamer's static_rng needs one of the Repels its search may use
   (Capture_needs.roamer_repel), the plan's named one first; another static
   target needs none. A Switch calibration allowed Rare Candies needs them in
   the bag (Capture_needs.calibration_candies). *)

open OUnit2
open Matchers
open Frlg_checkpoints

let stocks = Result.get_ok (Frlg_actions.Mart_plan.load ())

(* A one-event static RNG plan, its args [args] (JSON fields). *)
let static_rng_plan args =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
       "checkpoint": {"id": "s", "title": "Static RNG",
         "events": [
           {"id": "rng", "kind": "game_action", "action": "static_rng",
            "args": {"advances": [3300, 8000], "ball": "ultra-ball", %s}}]},
       "execution": {"menu": "full"}}|}
    args
  |> Yojson.Safe.from_string
  |> Plan_file.decode ~source:"s"
  |> Result.get_ok

let needs args =
  match Preflight.needs stocks ~before:None (static_rng_plan args) with
  | Ok needs -> needs
  | Error e -> assert_failure e

let roamer = {|"species": "raikou", "species_option": "target"|}

let repel_needs args =
  List.filter_map
    (function Need.Any_item items -> Some items | _ -> None)
    (needs args)

let names l = elements_are (List.map (equal_to ~printer:Fun.id) l)

let tests =
  [
    ( "a roamer needs one of the Repels" >:: fun _ ->
      assert_that (repel_needs roamer)
        (elements_are [ names [ "max-repel"; "super-repel"; "repel" ] ]) );
    ( "the plan's Repel comes first" >:: fun _ ->
      assert_that
        (repel_needs (roamer ^ {|, "repel": "repel"|}))
        (elements_are [ names [ "repel"; "max-repel"; "super-repel" ] ]) );
    ( "the need says any one is enough" >:: fun _ ->
      assert_that
        (List.map Need.describe
           (List.filter
              (function Need.Any_item _ -> true | _ -> false)
              (needs roamer)))
        (names [ "one of max-repel, super-repel, repel" ]) );
    ( "a static target needs no Repel" >:: fun _ ->
      assert_that
        (repel_needs {|"species": "snorlax", "trigger": "poke_flute"|})
        (elements_are []) );
    ( "max_rare_candies 3 needs 3 Rare Candies" >:: fun _ ->
      assert_that
        (List.map Need.describe
           (List.filter
              (function
                | Need.Item_at_least { item = "rare-candy"; _ } -> true
                | _ -> false)
              (needs (roamer ^ {|, "max_rare_candies": 3|}))))
        (names [ "rare-candy at least x3 (static_rng)" ]) );
    ( "no Rare Candy by default or on mGBA" >:: fun _ ->
      let candies args =
        List.filter
          (function
            | Need.Item_at_least { item = "rare-candy"; _ } -> true | _ -> false)
          (needs args)
      in
      assert_that (candies roamer) (elements_are []);
      assert_that
        (candies (roamer ^ {|, "max_rare_candies": 3, "frame_model": "mgba"|}))
        (elements_are []) );
  ]

let () = run_test_tt_main ("roamer_repel_need" >::: tests)
