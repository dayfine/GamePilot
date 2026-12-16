(* Unit tests for Swsh_actions.Wooloo_push, Wooloo_sweep and Wooloo_side:
   which Wooloo is herded and the move toward it, a sweep's goals and steps,
   and the lanes of a sweep that keeps to one side. *)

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
    (moves ("behind", 180., 312, 150))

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
    (moves ("behind", 270., 1200, 150))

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
    "../../readers/test/fixtures/scenes.probes.jsonl"

let test_flock_start_frame _ =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = List.assoc "wooloo/flock-start.jpg" fixture }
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

(* A one-lane sweep keeping to a side, at its wall: lanes reach 1 s of stick
   (400 px at 2.5 ms a pixel) from the wall. *)
let side_sweep side ~walled =
  let t =
    Sweep.start ~number:1 ~side:(Some side) ~lanes:1 ~lane_ms:1000 Sweep.origin
  in
  { t with position = { t.position with walled } }

let test_side_keeps_wool_within_its_lanes _ =
  let module Side = Swsh_actions.Wooloo_side in
  let west = side_sweep Swsh_rules.West ~walled:true in
  let east = side_sweep Swsh_rules.East ~walled:true in
  let far_east = wool 1460. 300. and near = wool 1060. 300. in
  let far_west = wool 460. 300. in
  assert_that (Side.outside west ~player far_east) (equal_to true);
  assert_that (Side.outside west ~player near) (equal_to false);
  assert_that (Side.outside east ~player far_west) (equal_to true);
  assert_that (Side.outside east ~player far_east) (equal_to false);
  (* Beyond the lanes, pushed toward the side; within them, north. *)
  assert_that
    (Side.move west ~player far_east)
    (equal_to (Push.move_aside ~player ~toward_west:true far_east));
  assert_that
    (Side.move west ~player near)
    (equal_to (Push.move_toward ~player near));
  (* Before the sweep reaches its wall, nothing is chased. *)
  assert_that
    (Side.targets (side_sweep Swsh_rules.West ~walled:false) [ near ])
    (equal_to []);
  assert_that (Side.targets west [ near ]) (equal_to [ near ])

(* A reference planner written directly for the Wooloo, north and sideways:
   Push_plan must plan the same moves. *)
module Reference = struct
  module Wool = Swsh_readers.Wooloo_flock

  type point = { x : float; y : float }
  type kind = Approach | Sidestep | Down | Align | Push

  let kind_name = function
    | Approach -> "approach"
    | Sidestep -> "sidestep"
    | Down -> "down"
    | Align -> "align"
    | Push -> "push"

  type move = {
    kind : kind;
    heading_deg : float;
    hold_ms : int;
    settle_ms : int;
  }

  let clearance_px = 90.
  let level_px = 30.
  let below_slack_px = 40.
  let aligned_px = 45.
  let ms_per_px = 2.5
  let far_px = 250.

  type times = {
    shortest : int;
    longest : int;
    sidestep : int;
    push : int;
    after_push : int;
    after_move : int;
  }

  let ms =
    {
      shortest = 250;
      longest = 1200;
      sidestep = 500;
      push = 1200;
      after_push = 300;
      after_move = 150;
    }

  let north = 0.
  let east = 90.
  let south = 180.
  let west = 270.

  let hold_for px =
    let held = int_of_float (px *. ms_per_px) in
    max ms.shortest (min ms.longest held)

  let sideways ~toward_east = if toward_east then east else west

  let hold kind heading_deg hold_ms =
    { kind; heading_deg; hold_ms; settle_ms = ms.after_move }

  let degrees_per_half_turn = 180.
  let full_turn = 360.

  let approach ~player (spot : point) =
    let dx = spot.x -. player.x and dy = spot.y -. player.y in
    let d = Float.hypot dx dy in
    if d <= far_px then None
    else
      let deg = Float.atan2 dx (-.dy) *. degrees_per_half_turn /. Float.pi in
      let deg = Float.round (if deg < 0. then deg +. full_turn else deg) in
      Some (hold Approach deg (hold_for d))

  let or_else f = function Some m -> m | None -> f ()

  let near_move ~player (target : Wool.blob) =
    let dx = target.x -. player.x in
    let behind = target.y +. target.radius +. clearance_px in
    let in_column = Float.abs dx < target.radius +. clearance_px in
    if player.y < target.y +. target.radius +. level_px && in_column then
      hold Sidestep (sideways ~toward_east:(dx <= 0.)) ms.sidestep
    else if player.y < behind -. below_slack_px then
      hold Down south (hold_for (behind -. player.y))
    else if Float.abs dx > aligned_px then
      hold Align (sideways ~toward_east:(dx > 0.)) (hold_for (Float.abs dx))
    else
      {
        kind = Push;
        heading_deg = north;
        hold_ms = ms.push;
        settle_ms = ms.after_push;
      }

  let move_toward ~player (target : Wool.blob) =
    let below = player.y > target.y +. target.radius +. level_px in
    let spot =
      { x = target.x; y = target.y +. target.radius +. clearance_px }
    in
    let far = if below then approach ~player spot else None in
    or_else (fun () -> near_move ~player target) far

  let near_aside ~player ~toward_west (target : Wool.blob) ~near_side ~behind_x
      =
    let dy = target.y -. player.y in
    if near_side && Float.abs dy < target.radius +. level_px then
      hold Sidestep south ms.sidestep
    else if near_side then
      hold Align
        (sideways ~toward_east:toward_west)
        (hold_for (Float.abs (behind_x -. player.x)))
    else if Float.abs dy > aligned_px then
      hold Align (if dy < 0. then north else south) (hold_for (Float.abs dy))
    else
      {
        kind = Push;
        heading_deg = sideways ~toward_east:(not toward_west);
        hold_ms = ms.sidestep;
        settle_ms = ms.after_push;
      }

  let move_aside ~player ~toward_west (target : Wool.blob) =
    let s = if toward_west then 1. else -1. in
    let reach = target.radius +. clearance_px in
    let behind_x = target.x +. (s *. reach) in
    let near_side = s *. (player.x -. target.x) < reach -. below_slack_px in
    let spot = { x = behind_x; y = target.y } in
    let far = if near_side then None else approach ~player spot in
    or_else
      (fun () -> near_aside ~player ~toward_west target ~near_side ~behind_x)
      far
end

(* Every move of the reference planner, over a grid of player spots, targets
   and radii, is Push_plan's. The reference names its backward moves "down"
   (pushing north) and "align" (sideways); Push_plan calls both "behind". *)
let reference_kind (m : Reference.move) ~goal =
  match m.kind with
  | Reference.Down -> "behind"
  | Reference.Align when m.heading_deg = Float.rem (goal +. 180.) 360. ->
      "behind"
  | k -> Reference.kind_name k

let same_moves _ =
  let range a b step =
    List.init (((b - a) / step) + 1) (fun i -> a + (i * step))
  in
  let player = { Push.x = 960.; y = 575. }
  and reference_player = { Reference.x = 960.; y = 575. } in
  let checked = ref 0 in
  List.iter
    (fun r ->
      List.iter
        (fun x ->
          List.iter
            (fun y ->
              let b =
                wool ~r:(float_of_int r)
                  (float_of_int x +. 0.5)
                  (float_of_int y)
              in
              let check name goal (o : Reference.move) (n : Push.move) =
                incr checked;
                assert_that
                  (Push.kind_name n.kind, n.heading_deg, n.hold_ms, n.settle_ms)
                  (equal_to
                     ~msg:
                       (Printf.sprintf "%s at (%.1f, %.0f) r %d" name b.x b.y r)
                     ~printer:(fun (k, h, ms, s) ->
                       Printf.sprintf "%s %.0f %d %d" k h ms s)
                     ( reference_kind o ~goal,
                       o.heading_deg,
                       o.hold_ms,
                       o.settle_ms ))
              in
              check "north" 0.
                (Reference.move_toward ~player:reference_player b)
                (Push.move_toward ~player b);
              List.iter
                (fun toward_west ->
                  check
                    (if toward_west then "west" else "east")
                    (if toward_west then 270. else 90.)
                    (Reference.move_aside ~player:reference_player ~toward_west
                       b)
                    (Push.move_aside ~player ~toward_west b))
                [ true; false ])
            (range 0 1080 15))
        (range 300 1620 15))
    [ 20; 40; 75; 150 ];
  assert_that !checked (equal_to ~printer:string_of_int (4 * 89 * 73 * 3))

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
           "same moves as the reference" >:: same_moves;
           "side keeps wool within its lanes"
           >:: test_side_keeps_wool_within_its_lanes;
           "hold clamped" >:: test_hold_is_clamped;
           "sweep goals" >:: test_sweep_goals;
           "sweep steps" >:: test_sweep_steps;
           "offset sweep lanes" >:: test_offset_sweep_lanes;
           "goal gives up" >:: test_goal_gives_up;
           "start row at the last mat" >:: test_start_row_at_the_last_mat;
           "flock start frame" >:: test_flock_start_frame;
         ])
