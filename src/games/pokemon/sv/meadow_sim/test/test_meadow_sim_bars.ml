(* The meadow simulator's validators (docs/design/sv/SV-Wild-Pokemon-Avoidance.md,
   "Validators"): plan 99.32's legs from Station 1's terrace to the gap right of
   the big tree, walked 50 times in each scene of the Station 1 to 2 scenes
   file with the real walk code. With avoidance a scene must pass at its bar;
   without it, a scene with a Pokémon on the path must fail, so the simulator
   still reproduces the battles it is there to prevent. The same scenes are
   gated again read through the console's reader noise, at their own bars.
   Scenes the walk cannot pass yet (a pale flyer, Pokémon the readers miss
   until close, a charge faster than the player, rocks) are printed, not
   gated. *)
open OUnit2
module Eval = Sv_meadow_sim.Meadow_eval
module Scene = Sv_meadow_sim.Meadow_scene

let plane =
  Scene.plane_of_json
    (Yojson.Basic.from_file
       "../../programs/autostory/planes/area-zero-station-1-to-2.plane.json")

let legs =
  let all =
    Scene.legs_of_json
      (Yojson.Basic.from_file
         "../../programs/autostory/plans/99.32-area-zero-station-2-sc-rock-c.plan.json")
  in
  let rec from = function
    | (l : Sv_meadow_sim.Meadow_run.leg) :: _ as legs
      when l.name = "to_big_tree_gap" ->
        legs
    | _ :: rest -> from rest
    | [] -> []
  in
  from all

let target = List.assoc_opt "big-tree-gap" plane.waypoints
let seeds = 50

(* The charge measured on 22 recorded notice events (2026-12-16): about the
   player's own speed; run c's second Girafarig (about 1.3) is a stress case. *)
let drive_charge = 1.0
let run_c_charge = 1.3

let scenes ~charge =
  Scene.scenes_of_json ~charge
    (Yojson.Basic.from_file "../scenes/area-zero-station-1-to-2.scenes.json")

let summary ?(settings = Eval.fitted) ~charge ~avoid name =
  match
    ( target,
      List.find_opt (fun (s : Scene.scene) -> s.name = name) (scenes ~charge) )
  with
  | Some target, Some scene ->
      let s = Eval.run plane legs ~target ~seeds settings ~avoid scene in
      print_endline (Eval.line s);
      s
  | _ -> assert_failure ("no target waypoint or no scene " ^ name)

let rate (s : Eval.summary) = float_of_int s.pass /. float_of_int s.seeds

(* Pass bars with avoidance at the measured charge, clean and through the
   console's noise: what the walk passes today, less a margin. *)
let pass_bars =
  [
    ("empty", 1.);
    ("friends", 1.);
    ("ahead", 0.9);
    ("herd", 0.85);
    ("walker", 0.85);
    ("no-flyer", 0.75);
  ]

let noisy_pass_bars =
  [
    ("empty", 1.);
    ("friends", 1.);
    ("ahead", 0.85);
    ("herd", 0.75);
    ("walker", 0.75);
    ("no-flyer", 0.7);
  ]

let noisy = { Eval.fitted with noise = Sv_meadow_sim.Meadow_noise.console }

(* Without avoidance these must fail at least this often. With the measured
   notice (2 s ahead, 1 s around, a 1.5 s charge) a plain walk gets past a
   Girafarig more often than with the old guess. *)
let plain_fail_bars = [ ("ahead", 0.5); ("herd", 0.65) ]
let friends_most_turns = 0.5

let pass_case ?(settings = Eval.fitted) ?(how = "") (name, bar) =
  "avoid passes " ^ name ^ how >:: fun _ ->
  let s = summary ~settings ~charge:drive_charge ~avoid:true name in
  assert_bool
    (Printf.sprintf "%s: %d/%d passed, bar %.0f%%" name s.pass s.seeds
       (100. *. bar))
    (rate s >= bar)

let plain_case (name, bar) =
  "plain fails " ^ name >:: fun _ ->
  let s = summary ~charge:drive_charge ~avoid:false name in
  assert_bool
    (Printf.sprintf "%s without avoidance: %d/%d passed, should fail %.0f%%"
       name s.pass s.seeds (100. *. bar))
    (1. -. rate s >= bar)

let friends_no_turns settings _ =
  let s = summary ~settings ~charge:drive_charge ~avoid:true "friends" in
  assert_bool
    (Printf.sprintf "%.1f turns a run with only friends in view" s.turns_per_run)
    (s.turns_per_run <= friends_most_turns)

(* Not gated: printed so a change that helps shows. *)
let known_gaps _ =
  ignore (summary ~charge:drive_charge ~avoid:true "flyer");
  let gaps =
    [
      "slab-side";
      "alert-slab";
      "gap-two";
      "wall-three";
      "crosser";
      "venomoth-in";
      "left-edge";
      "behind-body";
    ]
  in
  List.iter
    (fun settings ->
      List.iter
        (fun name ->
          ignore (summary ~settings ~charge:drive_charge ~avoid:true name))
        gaps)
    [ Eval.fitted; noisy ];
  ignore (summary ~charge:run_c_charge ~avoid:true "ahead");
  ignore (summary ~charge:run_c_charge ~avoid:true "herd")

let () =
  run_test_tt_main
    ("sv meadow simulator bars"
    >::: ("friends ask no turns" >:: friends_no_turns Eval.fitted)
         :: ("friends ask no turns, noisy" >:: friends_no_turns noisy)
         :: ("known gaps, printed" >:: known_gaps)
         :: List.map pass_case pass_bars
         @ List.map (pass_case ~settings:noisy ~how:", noisy") noisy_pass_bars
         @ List.map plain_case plain_fail_bars)
