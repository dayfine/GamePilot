(* The egg run that aims again when its eggs name another held frame. *)

open OUnit2
open Matchers
open Frlg_actions

type frame = Frlg_rng.Rng_calibration_history.state = {
  seed : int;
  advance : int;
}
[@@deriving show]

type end_ = Egg_rng.end_ =
  | Prepared
  | Prep_failed
  | Held_made
  | Held_logged
  | Held_failed
  | Shiny
  | Not_shiny
  | No_hatch
  | Party_full
  | Hatched
  | Ivs_logged
  | No_egg
  | Pond_shiny
  | Target_not_shiny
  | Pickup_failed
  | Held_missed of frame
[@@deriving show]

let aimed = { seed = 0x2EC0; advance = 1896 }
let found = { seed = 0x2EC0; advance = 1899 }

let plan attempts =
  match
    Egg_rng_plan.decode
      (match
         Yojson.Safe.from_string
           {|{"phase": "pickup", "compatibility": "medium", "tid": 15287,
             "sid": 51290}|}
       with
      | `Assoc fields -> fields
      | _ -> [])
  with
  | Ok p ->
      Egg_held_handoff.aim_at_frame { p with attempts } aimed ~verified:false
  | Error _ -> assert_failure "the plan decodes"

(* A run whose pickups end as [ends] in turn; the held frame and the attempts of
   each plan it searched a target for. [no_aim]: a frame with no target. *)
let run ?no_aim ~attempts ends =
  let left = ref ends and aims = ref [] in
  let pickup ~party:_ =
    match !left with
    | [] -> Error "no more pickups"
    | end_ :: rest ->
        left := rest;
        Ok end_
  in
  let steps : Egg_rng.game_steps =
    {
      prepare = (fun () -> false);
      held = (fun ~party:_ -> Error "not the held phase");
      pickup;
      egg_slot = (fun () -> None);
      hatch_on_lap = (fun _ -> false);
      check_hatched = (fun _ -> false);
      log = ignore;
    }
  in
  let steps_for (p : Egg_rng_plan.plan) =
    let advance = fst p.held_advances in
    aims := (advance, p.attempts) :: !aims;
    if no_aim = Some advance then Error "no shiny egg" else Ok steps
  in
  let r =
    Egg_pickup_reaim.run ~log:ignore ~steps_for (plan attempts) ~party:4
  in
  (r, List.rev !aims)

let missed_after n = (Egg_pickup_phase.Held_missed found, n)

type aims = (int * int) list [@@deriving show]

let case name (r, aims) ~aimed_at ~end_ ~attempts =
  name >:: fun _ ->
  assert_that aims (equal_to ~printer:show_aims aimed_at);
  match r with
  | Error e -> assert_failure e
  | Ok (o : Egg_rng.outcome) ->
      assert_that o.end_ (equal_to ~printer:show_end_ end_);
      assert_that o.attempts (equal_to ~printer:string_of_int attempts)

let tests =
  [
    case "a shiny at the first aim: no other"
      (run ~attempts:5 [ (Hatched_shiny, 2) ])
      ~aimed_at:[ (1896, 5) ]
      ~end_:Shiny ~attempts:2;
    case "another held frame: aimed at, on the attempts left"
      (run ~attempts:5 [ missed_after 1; (Hatched_shiny, 3) ])
      ~aimed_at:[ (1896, 5); (1899, 4) ]
      ~end_:Shiny ~attempts:4;
    case "named on the last attempt: the run ends"
      (run ~attempts:3 [ missed_after 3 ])
      ~aimed_at:[ (1896, 3) ]
      ~end_:(Held_missed found) ~attempts:3;
    case "no shiny from the frame found: the run ends"
      (run ~no_aim:1899 ~attempts:5 [ missed_after 1 ])
      ~aimed_at:[ (1896, 5); (1899, 4) ]
      ~end_:(Held_missed found) ~attempts:1;
    ( "no target for the first aim is the run's error" >:: fun _ ->
      assert_that
        (fst (run ~no_aim:1896 ~attempts:5 []) |> Result.is_error)
        (equal_to true) );
  ]

let () = run_test_tt_main ("egg_pickup_reaim" >::: tests)
