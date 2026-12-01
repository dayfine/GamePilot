(* Party_room's free slots for a withdraw and a store that carry a [skip_if]:
   on the same conditions they run or skip together, so the store frees the
   slot the withdraw took; on other conditions it may not. *)

open OUnit2
open Matchers
open Frlg_checkpoints

(* Withdraws a Horsea and stores the Seadra it becomes, the withdraw skipped
   once Seadra is seen and the store on [store_skip]. *)
let evolve_plan ~store_skip =
  Plan_file.decode ~source:"evolve"
    (Yojson.Safe.from_string
       (Printf.sprintf
          {|{"format": "gamepilot-checkpoint/1", "game": "frlg",
            "checkpoint": {"id": "evolve", "title": "Evolve one",
              "events": [
                {"id": "w", "kind": "game_action", "action": "pc_withdraw",
                 "args": {"species": "horsea"},
                 "skip_if": ["pokedex_seen:seadra"]},
                {"id": "d", "kind": "game_action", "action": "pc_deposit",
                 "args": {"species": ["seadra"]},
                 "skip_if": ["%s"]}]},
            "execution": {"menu": "full"}}|}
          store_skip))

(* Free slots two such checkpoints in a row need. *)
let free_for_two ~store_skip =
  Result.bind (evolve_plan ~store_skip) (fun p ->
      Result.map Party_room.free_needed (Party_room.chain_need [ p; p ]))

let int = equal_to ~printer:string_of_int

let suite =
  "party room pairing"
  >::: [
         ( "the same skip_if: each store frees its withdraw's slot, 1 free"
         >:: fun _ ->
           assert_that
             (free_for_two ~store_skip:"pokedex_seen:seadra")
             (is_ok_and_holds (int 1)) );
         ( "another skip_if: the stores free nothing, 2 free" >:: fun _ ->
           assert_that
             (free_for_two ~store_skip:"pokedex_seen:kingdra")
             (is_ok_and_holds (int 2)) );
       ]

let () = run_test_tt_main suite
