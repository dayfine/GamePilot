(* Unit tests for Swsh_actions.Wooloo_push and Wooloo_sweep: which Wooloo is
   herded and the move toward it, and a sweep's goals and steps. *)

open OUnit2
open Matchers
module Flock = Swsh_readers.Wooloo_flock
module Push = Swsh_actions.Wooloo_push
module Sweep = Swsh_actions.Wooloo_sweep

let wool ?(cut = false) ?(cut_below = false) ?(r = 40.) x y : Flock.blob =
  {
    kind = Wool;
    x;
    y;
    area = 3000.;
    radius = r;
    cut = cut || cut_below;
    cut_below;
  }

let player = Push.usual_player

let move_of target =
  let m = Push.move_toward ~player target in
  (Push.kind_name m.kind, m.heading_deg, m.hold_ms, m.settle_ms)

let moves =
  equal_to ~printer:(fun (k, h, ms, s) ->
      Printf.sprintf "%s %.0f %d %d" k h ms s)

let test_nearest_skips_cut_and_other_kinds _ =
  let far = wool 400. 200. and near = wool 900. 300. in
  let cut = wool ~cut:true 960. 500. in
  let shirt = { (wool 960. 575.) with kind = Flock.Player } in
  let picked =
    Push.nearest ~player
      (Push.targets ~avoid:(fun _ -> false) [ far; cut; shirt; near ])
  in
  assert_that picked (is_some_and (equal_to near))

let test_flock_cut_at_bottom_is_a_target _ =
  (* Wool cut at the bottom edge: a flock (wide) is a target, a lone Wooloo
     is not; a flock cut at a side is not either. *)
  let flock = wool ~cut_below:true ~r:230. 600. 1000. in
  let lone = wool ~cut_below:true ~r:70. 900. 1040. in
  let side = wool ~cut:true ~r:230. 100. 600. in
  assert_that
    (Push.targets ~avoid:(fun _ -> false) [ flock; lone; side ])
    (equal_to [ flock ])

let test_avoided_blob_is_not_a_target _ =
  let near = wool 900. 300. and far = wool 400. 200. in
  let avoid (b : Flock.blob) = b.x = near.x in
  assert_that
    (Push.nearest ~player (Push.targets ~avoid [ near; far ]))
    (is_some_and (equal_to far))

let test_sidestep_out_of_its_column _ =
  (* Level with the player and just right of it: step west, out of its way. *)
  assert_that (move_of (wool 1000. 560.)) (moves ("sidestep", 270., 500, 150));
  (* Level with the player and dead centre: step east. *)
  assert_that (move_of (wool 960. 520.)) (moves ("sidestep", 90., 500, 150))

let test_down_below_the_target _ =
  (* Beside its column, its edge plus 90 px is 700, 125 px below the player:
     312 ms south. *)
  assert_that
    (move_of (wool ~r:50. 1200. 560.))
    (moves ("down", 180., 312, 150))

let test_align_then_push _ =
  (* Below it and 200 px east of it: 500 ms west into its column. *)
  assert_that (move_of (wool 760. 400.)) (moves ("align", 270., 500, 150));
  assert_that (move_of (wool 1160. 400.)) (moves ("align", 90., 500, 150));
  (* Within 45 px of its column: push north, and look again soon. *)
  assert_that (move_of (wool 980. 300.)) (moves ("push", 0., 1200, 300))

let test_approach_far_wool _ =
  (* 345 px below the spot behind it: straight there, 862 ms; up and to the
     right, a slant. *)
  assert_that (move_of (wool 960. 100.)) (moves ("approach", 0., 862, 150));
  assert_that (move_of (wool 1300. 300.)) (moves ("approach", 67., 924, 150));
  (* Pushing west, from the east (its far side): straight to the spot beside
     it. Pushing east from the east (its near side): west past it first. *)
  let aside ~toward_west b =
    let m = Push.move_aside ~player ~toward_west b in
    (Push.kind_name m.kind, m.heading_deg, m.hold_ms, m.settle_ms)
  in
  assert_that
    (aside ~toward_west:true (wool 400. 300.))
    (moves ("approach", 303., 1200, 150));
  assert_that
    (aside ~toward_west:false (wool 300. 100.))
    (moves ("align", 270., 1200, 150))

let test_hold_is_clamped _ =
  assert_that (Push.hold_for 10.) (equal_to ~printer:string_of_int 250);
  assert_that (Push.hold_for 2000.) (equal_to ~printer:string_of_int 1200)

(* Sweeps. *)

let goals t = List.map Sweep.goal_name t.Sweep.goals
let names = equal_to ~printer:(String.concat ", ")

let test_sweep_goals _ =
  let t =
    Sweep.start ~number:1 ~side:None ~lanes:2 ~lane_ms:1000 Sweep.origin
  in
  assert_that (goals t)
    (names
       [
         "start row";
         "west wall";
         "lane 1 column";
         "lane 1 far wall";
         "lane 1 start row";
         "lane 2 column";
         "lane 2 far wall";
         "lane 2 start row";
       ])

let step =
  equal_to ~printer:(function
    | None -> "none"
    | Some (s : Sweep.step) -> Printf.sprintf "%.0f/%d" s.heading_deg s.hold_ms)

let next t = Sweep.next_step (Sweep.settle t ~mat_behind:false) ~step_ms:500

let test_sweep_steps _ =
  let away = Sweep.{ east_ms = -800.; north_ms = 1200.; walled = false } in
  let t = Sweep.start ~number:1 ~side:None ~lanes:2 ~lane_ms:1000 away in
  (* Back to the start row in short steps, the last one shorter. *)
  assert_that (next t) (step (Some { heading_deg = 180.; hold_ms = 500 }));
  let t = { t with position = { t.position with north_ms = 150. } } in
  assert_that (next t) (step (Some { heading_deg = 180.; hold_ms = 150 }));
  (* On the row: the west wall, ended by two steps that do not move, which
     sets the column to 0. *)
  let t =
    Sweep.settle
      { t with position = { t.position with north_ms = 0. } }
      ~mat_behind:false
  in
  let s = { Sweep.heading_deg = 270.; hold_ms = 500 } in
  assert_that (next t) (step (Some s));
  let t, ended = Sweep.after_step t s ~moved_ms:0. ~stalled:true in
  assert_that ended is_none;
  let t, ended = Sweep.after_step t s ~moved_ms:40. ~stalled:false in
  assert_that (Option.map Sweep.goal_name ended) (equal_to (Some "west wall"));
  assert_that t.position.east_ms (equal_to ~printer:string_of_float 0.);
  (* Lane 1's column is the wall's; lane 2's is 1000 ms east. *)
  assert_that (next t) (step (Some { heading_deg = 0.; hold_ms = 500 }));
  let t = { t with goals = List.filteri (fun i _ -> i >= 3) t.goals } in
  assert_that (goals t)
    (names [ "lane 2 column"; "lane 2 far wall"; "lane 2 start row" ]);
  assert_that (next t) (step (Some { heading_deg = 90.; hold_ms = 500 }));
  let t = Sweep.chased t ~heading_deg:90. ~moved_ms:950. in
  assert_that (next t) (step (Some { heading_deg = 0.; hold_ms = 500 }))

let test_offset_sweep_lanes _ =
  let t =
    Sweep.start ~number:2 ~side:None ~lanes:1 ~lane_ms:1000 Sweep.origin
  in
  let t = { t with goals = List.tl (List.tl t.goals) } in
  assert_that (next t) (step (Some { heading_deg = 90.; hold_ms = 500 }))

let test_goal_gives_up _ =
  let t =
    Sweep.start ~number:1 ~side:None ~lanes:1 ~lane_ms:1000 Sweep.origin
  in
  let s = { Sweep.heading_deg = 270.; hold_ms = 500 } in
  let rec walk t n =
    let t = Sweep.settle t ~mat_behind:false in
    match Sweep.after_step t s ~moved_ms:500. ~stalled:false with
    | _, Some g -> (n, Sweep.goal_name g)
    | t, None -> walk t (n + 1)
  in
  assert_that (walk t 1) (equal_to (60, "west wall"));
  (* A lane's goal gives up after 20. *)
  let t = { t with goals = List.tl (List.tl (List.tl t.goals)) } in
  assert_that (goals t) (names [ "lane 1 far wall"; "lane 1 start row" ]);
  assert_that (walk t 1) (equal_to (20, "lane 1 far wall"))

let test_start_row_at_the_last_mat _ =
  (* Far north by the count of time, the last pen's mat shows below the
     player: the start row is reached and becomes row 0. *)
  let t =
    Sweep.start ~number:1 ~side:None ~lanes:1 ~lane_ms:1000
      Sweep.{ east_ms = 0.; north_ms = 9000.; walled = false }
  in
  assert_that
    (goals (Sweep.settle t ~mat_behind:false))
    (names
       [
         "start row";
         "west wall";
         "lane 1 column";
         "lane 1 far wall";
         "lane 1 start row";
       ]);
  let t = Sweep.settle t ~mat_behind:true in
  assert_that (goals t)
    (names
       [ "west wall"; "lane 1 column"; "lane 1 far wall"; "lane 1 start row" ]);
  assert_that t.position.north_ms (equal_to ~printer:string_of_float 0.)

(* The reader's frame of the flock at the start: the nearest wool to the
   player's shirt is a Wooloo right ahead of it: push. *)
let fixture =
  Image_probe_fixtures.read_image_probes
    "../../readers/test/fixtures/wooloo.probes.jsonl"

let test_flock_start_frame _ =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = List.assoc "flock-start.jpg" fixture }
  in
  let player =
    Option.fold ~none:Push.usual_player
      ~some:(fun (x, y) -> Push.{ x; y })
      (Flock.player m)
  in
  match
    Push.nearest ~player (Push.targets ~avoid:(fun _ -> false) (Flock.wool m))
  with
  | None -> assert_failure "no target on the flock's frame"
  | Some target ->
      (* Within a pixel: its centre can end in .5, which printf rounds
         differently on Windows. *)
      let m = Push.move_toward ~player target in
      let near a b = Float.abs (a -. b) <= 1. in
      assert_that
        (near target.x 966., near target.y 340., Push.kind_name m.kind)
        (equal_to (true, true, "push"))

let () =
  run_test_tt_main
    ("wooloo_push"
    >::: [
           "flock cut at bottom: target"
           >:: test_flock_cut_at_bottom_is_a_target;
           "nearest skips cut and other kinds"
           >:: test_nearest_skips_cut_and_other_kinds;
           "avoided blob" >:: test_avoided_blob_is_not_a_target;
           "sidestep" >:: test_sidestep_out_of_its_column;
           "down" >:: test_down_below_the_target;
           "align then push" >:: test_align_then_push;
           "approach far wool" >:: test_approach_far_wool;
           "hold clamped" >:: test_hold_is_clamped;
           "sweep goals" >:: test_sweep_goals;
           "sweep steps" >:: test_sweep_steps;
           "offset sweep lanes" >:: test_offset_sweep_lanes;
           "goal gives up" >:: test_goal_gives_up;
           "start row at the last mat" >:: test_start_row_at_the_last_mat;
           "flock start frame" >:: test_flock_start_frame;
         ])
