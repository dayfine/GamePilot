(* The meadow simulator's validators (docs/design/sv/SV-Wild-Pokemon-Avoidance.md,
   "Validators"): plan 99.32's legs from Station 1's terrace to the gap right of
   the big tree, walked 50 times in each scene of the Station 1 to 2 scenes
   file with the real walk code. With avoidance a scene must pass at its bar;
   without it, a scene with a Pokémon on the path must fail, so the simulator
   still reproduces the battles it is there to prevent. The same scenes are
   gated again read through the console's reader noise, at their own bars.
   A curious Venomoth, which the readers do not see, must be passed by its "?"
   alone, and fail with the "?" unread. Scenes the walk cannot pass yet (a pale flyer, Pokémon the readers miss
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

let summary ?(settings = Eval.fitted) ?(legs = legs) ~charge ~avoid name =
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
    ("curious-flyer", 0.9);
  ]

let noisy_pass_bars =
  [
    ("empty", 1.);
    ("friends", 1.);
    ("ahead", 0.85);
    ("herd", 0.75);
    ("walker", 0.75);
    ("no-flyer", 0.7);
    ("curious-flyer", 0.9);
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

(* A Venomoth the herd reader never sees shows its "?" a second before it flies
   at the player: with avoidance but the "?" not shown to the walk, it must
   still fail this often (6 of 50 passed, 2026-12-16), so the pass above is the
   "?"'s doing. *)
let curious_fail_bar = 0.8

let unshown_curious_fails _ =
  let settings = { Eval.fitted with curious = false } in
  let s = summary ~settings ~charge:drive_charge ~avoid:true "curious-flyer" in
  assert_bool
    (Printf.sprintf "curious-flyer with no \"?\" read: %d/%d passed" s.pass
       s.seeds)
    (1. -. rate s >= curious_fail_bar)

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
      "curious-flyer-slab";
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

(* After a fled battle (Sv_walk.Flee_reaim): the legs cut at their camera
   turns, each following a far landmark down its heading, and a flee leaving
   the camera at a random heading. *)
let followed_legs = List.concat_map Sv_meadow_sim.Meadow_run.followed legs
let fled ~reaim = { Eval.fitted with fled_camera = true; reaim }

let fled_summary ~reaim ~avoid name =
  summary ~settings:(fled ~reaim) ~legs:followed_legs ~charge:drive_charge
    ~avoid name

let arrived_rate (s : Eval.summary) =
  float_of_int s.arrived /. float_of_int s.seeds

(* Bars over 50 seeds, measured 2026-12-16 (arrived without re-aim, with):
   ahead plain 25 and 49, walker plain 33 and 50, herd plain 17 (9 falls) and
   25 (no fall, as many as with the camera kept), herd with avoidance 44 and
   50. Plain walks meet the battles the flee is there for. *)
let reaim_bars =
  [ ("ahead", false, 0.9); ("walker", false, 0.9); ("herd", true, 0.9) ]

let no_reaim_bars = [ ("ahead", 0.6); ("walker", 0.75) ]
let herd_plain_reaim_bar = 0.4
let how avoid = if avoid then "with avoidance" else "plain"

let reaim_case (name, avoid, bar) =
  "fled camera, re-aimed: " ^ name ^ " " ^ how avoid >:: fun _ ->
  let s = fled_summary ~reaim:true ~avoid name in
  assert_bool
    (Printf.sprintf "%s: %d/%d arrived, bar %.0f%%" name s.arrived s.seeds
       (100. *. bar))
    (arrived_rate s >= bar)

let no_reaim_case (name, bar) =
  "fled camera, no re-aim: " ^ name ^ " strays" >:: fun _ ->
  let s = fled_summary ~reaim:false ~avoid:false name in
  assert_bool
    (Printf.sprintf "%s without re-aim: %d/%d arrived, at most %.0f%%" name
       s.arrived s.seeds (100. *. bar))
    (arrived_rate s <= bar)

(* The herd plain walk strays as often with the camera kept; re-aim's part is
   that it does not fall. *)
let herd_reaim_no_fall _ =
  let s = fled_summary ~reaim:true ~avoid:false "herd" in
  assert_equal ~printer:string_of_int 0 s.fall;
  assert_bool
    (Printf.sprintf "herd: %d/%d arrived" s.arrived s.seeds)
    (arrived_rate s >= herd_plain_reaim_bar)

let () =
  run_test_tt_main
    ("sv meadow simulator bars"
    >::: ("friends ask no turns" >:: friends_no_turns Eval.fitted)
         :: ("friends ask no turns, noisy" >:: friends_no_turns noisy)
         :: ("known gaps, printed" >:: known_gaps)
         :: List.map pass_case pass_bars
         @ List.map (pass_case ~settings:noisy ~how:", noisy") noisy_pass_bars
         @ List.map plain_case plain_fail_bars
         @ [ "the \"?\" unread fails curious-flyer" >:: unshown_curious_fails ]
         @ List.map reaim_case reaim_bars
         @ List.map no_reaim_case no_reaim_bars
         @ [
             "fled camera, re-aimed: herd plain does not fall"
             >:: herd_reaim_no_fall;
           ])
