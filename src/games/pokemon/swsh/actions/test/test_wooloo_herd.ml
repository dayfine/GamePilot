(* Unit tests for Swsh_actions.Wooloo_push, Wooloo_sweep, Wooloo_timing,
   Wooloo_pen_end, Wooloo_track, Wooloo_progress and Wooloo_herd: which Wooloo
   is herded and the move toward it, a sweep's goals and steps, goal times,
   the pen's end on its bales, blob tracking, progress and the blacklist, and
   the herd's closed loop in a fake pen (walls, chases, cleared screens and the
   end). *)

open OUnit2
open Matchers
module Flock = Swsh_readers.Wooloo_flock
module Push = Swsh_actions.Wooloo_push
module Sweep = Swsh_actions.Wooloo_sweep
module Track = Swsh_actions.Wooloo_track
module Progress = Swsh_actions.Wooloo_progress
module Herd = Swsh_actions.Wooloo_herd
module Search = Swsh_actions.Wooloo_search
module Timing = Swsh_actions.Wooloo_timing
module Pen_end = Swsh_actions.Wooloo_pen_end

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
let count = equal_to ~printer:string_of_int
let text = equal_to ~printer:Fun.id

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
    Sweep.start ~number:1 ~side:None ~south_wall:false ~lanes:2 ~lane_ms:1000
      Sweep.origin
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
       ]);
  let t =
    Sweep.start ~number:1 ~side:None ~south_wall:true ~lanes:1 ~lane_ms:1000
      Sweep.origin
  in
  assert_that (goals t)
    (names
       [
         "south wall";
         "west wall";
         "lane 1 column";
         "lane 1 far wall";
         "lane 1 south wall";
       ])

let step =
  equal_to ~printer:(function
    | None -> "none"
    | Some (s : Sweep.step) -> Printf.sprintf "%.0f/%d" s.heading_deg s.hold_ms)

let next t = Sweep.next_step (Sweep.settle t ~mat_behind:false) ~step_ms:500

let test_sweep_steps _ =
  let away = Sweep.{ east_ms = -800.; north_ms = 1200.; walled = false } in
  let t =
    Sweep.start ~number:1 ~side:None ~south_wall:false ~lanes:2 ~lane_ms:1000
      away
  in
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
    Sweep.start ~number:2 ~side:None ~south_wall:false ~lanes:1 ~lane_ms:1000
      Sweep.origin
  in
  let t = { t with goals = List.tl (List.tl t.goals) } in
  assert_that (next t) (step (Some { heading_deg = 90.; hold_ms = 500 }))

let test_goal_gives_up _ =
  let t =
    Sweep.start ~number:1 ~side:None ~south_wall:false ~lanes:1 ~lane_ms:1000
      Sweep.origin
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
    Sweep.start ~number:1 ~side:None ~south_wall:false ~lanes:1 ~lane_ms:1000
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

let test_goal_lines _ =
  let t =
    Sweep.start ~number:1 ~side:None ~south_wall:false ~lanes:1 ~lane_ms:1000
      Sweep.origin
  in
  let timing, lines = Timing.follow Timing.start t ~now:0. ~wool:0 in
  assert_that lines (names []);
  let timing, lines = Timing.follow timing t ~now:500. ~wool:0 in
  assert_that lines (names []);
  let t = { t with goals = List.tl t.goals } in
  let timing, lines = Timing.follow timing t ~now:2500. ~wool:0 in
  assert_that lines (names [ "SwSh herd sweep 1, start row: 2.5 s." ]);
  let _, lines =
    Timing.follow timing { t with goals = [] } ~now:4000. ~wool:0
  in
  assert_that lines (names [ "SwSh herd sweep 1, west wall: 1.5 s." ])

(* The pen's end. *)

let reason = equal_to ~printer:(Option.value ~default:"none")

let sight ?(bales = false) ?(bales_far = false) ?(falling = false)
    ?(mat_near = false) () : Pen_end.sight =
  { bales; bales_far; falling; mat_near }

let test_pen_end_on_the_bales _ =
  let near t = Pen_end.note t (sight ~mat_near:true ()) in
  (* Never seen: the mat near without bales is not the end (the last pen's
     mat at the start); nor once seen only in the top strip. *)
  assert_that
    (Pen_end.ended ~wool_left:false (near (near Pen_end.start)))
    (reason None);
  let far = Pen_end.note Pen_end.start (sight ~bales_far:true ()) in
  assert_that (Pen_end.ended ~wool_left:false (near (near far))) (reason None);
  let seen = Pen_end.note Pen_end.start (sight ~bales:true ~mat_near:true ()) in
  assert_that (Pen_end.ended ~wool_left:false (near seen)) (reason None);
  assert_that
    (Pen_end.ended ~wool_left:false (near (near seen)))
    (reason (Some "the bales are gone, the mat in view"));
  (* A look with the bales in between starts the count again. *)
  let again = Pen_end.note (near seen) (sight ~bales:true ~mat_near:true ()) in
  assert_that (Pen_end.ended ~wool_left:false (near again)) (reason None)

let test_pen_end_wool_left _ =
  (* The board says Wooloo are left: missing bales do not end the pen; their
     cutscene does. *)
  let near t = Pen_end.note t (sight ~mat_near:true ()) in
  let seen = Pen_end.note Pen_end.start (sight ~bales:true ~mat_near:true ()) in
  assert_that (Pen_end.ended ~wool_left:true (near (near seen))) (reason None);
  assert_that
    (Pen_end.ended ~wool_left:true (Pen_end.note seen (sight ~falling:true ())))
    (reason (Some "the bales fell (their cutscene)"))

let test_pen_end_on_the_cutscene _ =
  (* The bales falling end the pen at once, seen before or not. *)
  assert_that
    (Pen_end.ended ~wool_left:false
       (Pen_end.note Pen_end.start (sight ~falling:true ())))
    (reason (Some "the bales fell (their cutscene)"))

let test_pen_end_looking_north _ =
  let rec look t n ~moved_ms ~bales_far =
    if n = 0 then t
    else
      let t = Pen_end.moved t ~heading_deg:0. ~moved_ms in
      look (Pen_end.note t (sight ~bales_far ())) (n - 1) ~moved_ms ~bales_far
  in
  let check from n ~moved_ms ~bales_far =
    Pen_end.ended ~wool_left:false (look from n ~moved_ms ~bales_far)
  in
  (* Seen in the top strip only, as from the pen's south half. *)
  let seen = Pen_end.note Pen_end.start (sight ~bales_far:true ()) in
  assert_that (check seen 23 ~moved_ms:450. ~bales_far:false) (reason None);
  assert_that
    (check seen 24 ~moved_ms:450. ~bales_far:false)
    (reason (Some "the bales have not shown in 24 looks north"));
  (* Bales in the strip still count as shown; holds north that did not move,
     or other headings, do not count. *)
  assert_that (check seen 30 ~moved_ms:450. ~bales_far:true) (reason None);
  assert_that (check seen 30 ~moved_ms:40. ~bales_far:false) (reason None);
  let east = Pen_end.moved seen ~heading_deg:90. ~moved_ms:450. in
  assert_that
    (Pen_end.ended ~wool_left:false (Pen_end.note east (sight ())))
    (reason None)

let test_lane_lines _ =
  let t =
    Sweep.start ~number:2 ~side:None ~south_wall:false ~lanes:2 ~lane_ms:1000
      Sweep.origin
  in
  let at_lane = { t with goals = List.tl (List.tl t.goals) } in
  let mark, line = Sweep.lane_change at_lane None ~now:1000. ~wool:6 in
  assert_that line is_none;
  let done_ = { t with goals = [] } in
  let _, line = Sweep.lane_change done_ mark ~now:8500. ~wool:4 in
  assert_that line
    (equal_to
       (Some
          "SwSh herd sweep 2 (half a lane east), lane 1: 7.5 s, wool in the \
           pen 6 -> 4."));
  assert_that (Sweep.describe at_lane)
    (text "sweep 2, lane 1 column, 0.0 s E 0.0 s N")

(* Tracking. *)

let test_track_matches _ =
  let before = [ wool 800. 400.; wool 300. 100.; wool 1500. 900. ] in
  let after = [ wool 802. 350.; wool 300. 104.; wool 100. 100. ] in
  assert_that
    (Track.describe ~before ~after)
    (text "(300, 100) still, (800, 400) N 50 px; 1 new, 1 gone");
  let m : Track.move =
    { from = { x = 0.; y = 0. }; onto = { x = 40.; y = 50. } }
  in
  assert_that (Track.direction m) (text "SE")

let test_progress_rolled_and_fewer _ =
  let at : Push.point = { x = 980.; y = 300. } in
  let t = Progress.note_look Progress.start [ wool 980. 300.; wool 1. 1. ] in
  assert_that t.since_progress (count 1);
  let pushed = Progress.moved t at ~pushing:true in
  (* Still there: no progress. *)
  let t = Progress.note_look pushed [ wool 985. 305.; wool 1. 1. ] in
  assert_that t.since_progress (count 2);
  (* Gone from its spot: progress. *)
  let t = Progress.note_look pushed [ wool 980. 100.; wool 1. 1. ] in
  assert_that t.since_progress (count 0);
  (* Fewer than ever: progress, sweeps without progress back to 0. *)
  let t = Progress.sweep_started t in
  assert_that t.sweeps_since_progress (count 1);
  let t = Progress.note_look t [ wool 1. 1. ] in
  assert_that (t.since_progress, t.sweeps_since_progress) (equal_to (0, 0))

let test_progress_blacklist _ =
  let at : Push.point = { x = 1000.; y = 700. } in
  let rec sight t n =
    if n = 0 then t else sight (Progress.sighting t at) (n - 1)
  in
  let t = sight (Progress.moved Progress.start at ~pushing:false) 3 in
  assert_that (Progress.stuck t) (equal_to false);
  let t = Progress.sighting t at in
  assert_that (Progress.stuck t) (equal_to true);
  let t = Progress.avoid t ~step:5 at in
  assert_that (Progress.avoids t (wool 1080. 650.)) (equal_to true);
  assert_that (Progress.avoids t (wool 500. 300.)) (equal_to false);
  let t = Progress.expire t ~step:(5 + Progress.blacklist_steps) in
  assert_that (Progress.avoids t (wool 1000. 700.)) (equal_to false)

let test_progress_seen _ =
  (* Five steps on one unmoving target, then blacklisted: none of them count
     as wool seen; a step that saw wool without chasing it does. *)
  let at : Push.point = { x = 1000.; y = 700. } in
  let rec chase t n =
    if n = 0 then t
    else
      let t = Progress.chasing (Progress.sighting t at) in
      chase (Progress.moved t at ~pushing:false) (n - 1)
  in
  let t = chase (Progress.sweep_started Progress.start) 5 in
  assert_that t.seen (count 5);
  let t = Progress.avoid t ~step:5 at in
  assert_that t.seen (count 0);
  assert_that (Progress.saw_wool t).seen (count 1)

(* The herd in a fake pen: the player starts on the start row at the west
   wall; holds move it (ms of stick) up to the far wall 1 s north, the west
   wall, and with [south_wall] a south wall on the start row. A hold that
   cannot move all the way stalls. *)

type call = Hold of float * int | Clear [@@deriving show]

let field ?player ?(bales = false) ?(mat_near = false) blobs : Herd.look =
  {
    on_field = true;
    wool = blobs;
    landed = 0;
    player;
    pen = sight ~bales ~mat_near ();
    mat_behind = false;
  }

let off_field : Herd.look =
  {
    on_field = false;
    wool = [];
    landed = 0;
    player = None;
    pen = Pen_end.nothing;
    mat_behind = false;
  }

let far_ms = 1000.

let herd ?(max_steps = 200) ?(stall_steps = 15) ?(lanes = 1) ?(max_sweeps = 3)
    ?(south_wall = false) ?side ?(east_wall = Float.infinity)
    ?(clear = fun () -> Ok ()) ?(after = field []) ?board ?south_wool looks =
  let looks = ref looks and calls = ref [] and clock = ref 0. in
  let x = ref 0. and y = ref 0. and logs = ref [] in
  let move heading ms =
    let ms = float_of_int ms in
    let go r lo hi d =
      let target = Float.min hi (Float.max lo (!r +. d)) in
      let moved = Float.abs (target -. !r) in
      r := target;
      moved
    in
    match heading with
    | 0. -> go y Float.neg_infinity far_ms ms
    | 180. -> go y (if south_wall then 0. else Float.neg_infinity) far_ms (-.ms)
    | 90. -> go x 0. east_wall ms
    | _ -> go x 0. east_wall (-.ms)
  in
  let steps : Herd.game_steps =
    {
      look =
        (fun () ->
          match !looks with
          | l :: rest ->
              looks := rest;
              l
          | [] -> (
              match south_wool with
              | Some blobs -> field (if !y <= 200. then blobs else [])
              | None -> after));
      hold =
        (fun ~heading_deg ~hold_ms ->
          calls := Hold (heading_deg, hold_ms) :: !calls;
          clock := !clock +. float_of_int hold_ms;
          let moved_ms = move heading_deg hold_ms in
          Ok { moved_ms; stalled = moved_ms < float_of_int hold_ms });
      wait = (fun ms -> clock := !clock +. float_of_int ms);
      clear_screen =
        (fun () ->
          calls := Clear :: !calls;
          clear ());
      now = (fun () -> !clock);
      log = (fun line -> logs := line :: !logs);
      read_board = (fun () -> board);
    }
  in
  let result =
    Herd.run steps
      {
        max_steps;
        stall_steps;
        lanes;
        step_ms = 500;
        lane_ms = 1000;
        max_sweeps;
        south_wall;
        side;
      }
  in
  (result, List.rev !calls, List.rev !logs)

let calls =
  equal_to ~printer:(fun l -> String.concat "; " (List.map show_call l))

let code = function
  | Ok (_ : Herd.summary) -> "ok"
  | Error (c : Engine_run.Failure.cause) -> c.code

let codes = equal_to ~printer:Fun.id

let contains needle l =
  let n = String.length needle in
  let rec at i =
    i + n <= String.length l && (String.sub l i n = needle || at (i + 1))
  in
  at 0

let has_line logs prefix =
  assert_that
    (List.exists (fun l -> String.starts_with ~prefix l) logs)
    (equal_to ~msg:prefix true)

(* One lane of an empty pen: west twice into the wall, north two steps and two
   more into the far wall, back south two steps to the start row. *)
let empty_lane =
  [
    Hold (270., 500);
    Hold (270., 500);
    Hold (0., 500);
    Hold (0., 500);
    Hold (0., 500);
    Hold (0., 500);
    Hold (180., 500);
    Hold (180., 500);
  ]

let test_empty_pen_ends_after_one_sweep _ =
  let result, made, logs = herd [] in
  assert_that made (calls empty_lane);
  has_line logs "SwSh herd sweep 1, lane 1: ";
  (* The look that finds the sweep done is a ninth step. *)
  has_line logs "SwSh herd: the pen is empty after 1 sweeps, 9 steps";
  match result with
  | Ok s -> assert_that (s.sweeps, s.steps, s.cleared) (equal_to (1, 9, 0))
  | Error c -> assert_failure c.detail

let test_lanes_west_to_east _ =
  let result, made, logs = herd ~lanes:2 [] in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (empty_lane
       @ [
           Hold (90., 500);
           Hold (90., 500);
           Hold (0., 500);
           Hold (0., 500);
           Hold (0., 500);
           Hold (0., 500);
           Hold (180., 500);
           Hold (180., 500);
         ]));
  has_line logs "SwSh herd sweep 1, lane 2: "

let test_chases_wool_off_the_lane_then_resumes _ =
  (* On the way north a Wooloo shows to the east: the herd aligns with it,
     then it is gone and the walk north carries on from there. Having chased
     wool, the herd sweeps again, and that sweep finds the pen empty. *)
  let looks =
    [ field []; field []; field []; field []; field [ wool 1300. 300. ] ]
  in
  let result, made, logs = herd looks in
  assert_that (code result) (codes "ok");
  assert_that
    (List.filteri (fun i _ -> i < 5) made)
    (calls
       [
         Hold (270., 500);
         Hold (270., 500);
         Hold (0., 500);
         Hold (67., 924);
         Hold (0., 500);
       ]);
  has_line logs "SwSh herd: the pen is empty after 2 sweeps"

let test_wool_in_the_lane_is_walked_not_chased _ =
  (* Straight ahead on the way north: pushed by the walk, but seen, so the
     sweep is not empty and a second sweep (half a lane east: one more step)
     follows. *)
  let looks = [ field []; field []; field []; field [ wool 970. 400. ] ] in
  let result, made, _ = herd looks in
  assert_that (code result) (codes "ok");
  assert_that (List.filteri (fun i _ -> i < 8) made) (calls empty_lane);
  assert_that (List.length made) (count 17)

let test_far_wool_in_the_lane_is_approached _ =
  (* Straight ahead but far: the herd closes in on it at once. *)
  let looks = [ field []; field []; field []; field [ wool 970. 150. ] ] in
  let _, made, _ = herd looks in
  assert_that
    (List.filteri (fun i _ -> i < 3) made)
    (calls [ Hold (270., 500); Hold (270., 500); Hold (2., 737) ])

let test_stays_behind_the_flock _ =
  (* Far wool: one long approach; then the player is right behind it and
     pushes again after each short settle, the gap staying at about 150 px. *)
  let looks =
    [
      field [];
      field [ wool 960. 100. ];
      field [ wool 960. 420. ];
      field [ wool 960. 410. ];
      field [ wool 960. 415. ];
    ]
  in
  let _, made, logs = herd looks in
  assert_that
    (List.filteri (fun i _ -> i < 4) made)
    (calls
       [ Hold (0., 862); Hold (0., 1200); Hold (0., 1200); Hold (0., 1200) ]);
  has_line logs
    "SwSh herd 1 (sweep 1, west wall, 0.0 s E 0.0 s N): 1 in the pen, 0 \
     landed, nearest 475 px";
  List.iter
    (fun (n, px) ->
      assert_that
        (List.exists
           (fun l ->
             String.starts_with ~prefix:(Printf.sprintf "SwSh herd %d (" n) l
             && contains (Printf.sprintf "nearest %d px" px) l)
           logs)
        (equal_to ~msg:(string_of_int n) true))
    [ (2, 155); (3, 165); (4, 160) ]

let test_battle_is_cleared_and_herding_goes_on _ =
  (* A trainer's challenge in the middle of the walk north: cleared, then a
     sweep from where the player stands; the field shows again at once. *)
  let looks = [ field []; field []; field []; field []; off_field ] in
  let result, made, logs = herd looks in
  assert_that (code result) (codes "ok");
  assert_that
    (List.filteri (fun i _ -> i < 4) made)
    (calls [ Hold (270., 500); Hold (270., 500); Hold (0., 500); Clear ]);
  has_line logs
    "SwSh herd: the pen is empty after 2 sweeps, 14 steps (0 pushes), 1 \
     screens cleared"

let test_clearing_fails _ =
  let clear () = Error (Engine_run.Failure.cause "mash_timeout" "stuck") in
  let result, _, _ = herd ~clear [ field []; off_field ] in
  assert_that (code result) (codes "mash_timeout")

let test_field_does_not_come_back _ =
  let result, made, _ = herd ~after:off_field [ field []; off_field ] in
  assert_that (code result) (codes "herd_no_field");
  assert_that made (calls [ Clear ])

let test_first_frame_off_field_fails _ =
  (* Polled every 250 ms for 5 s: 20 waits, then the 21st look fails. *)
  let result, made, _ = herd ~after:off_field [] in
  assert_that (code result) (codes "herd_no_field");
  assert_that made (calls [])

let test_unmoving_wool_does_not_keep_the_pen_open _ =
  (* The count board, below the mat's edge: chased four times without moving,
     then ignored, and the sweep that only saw it finds the pen empty. *)
  let board = wool ~r:30. 1000. 700. in
  let result, made, logs = herd ~after:(field [ board ]) [] in
  assert_that (code result) (codes "ok");
  assert_that
    (List.filteri (fun i _ -> i < 4) made)
    (calls (List.init 4 (fun _ -> Hold (270., 500))));
  has_line logs "SwSh herd 5: the target at (1000, 700) has not moved";
  has_line logs "SwSh herd: the pen is empty after 1 sweeps"

(* Wool that hops between two spots: chased for ever, never progress. *)
let restless =
  let a = wool 1200. 560. and c = wool 1250. 560. in
  List.init 400 (fun i -> field [ (if i mod 2 = 0 then a else c) ])

let test_stalls_after_max_sweeps _ =
  let result, _, logs =
    herd ~max_steps:400 ~stall_steps:3 ~max_sweeps:2 restless
  in
  assert_that (code result) (codes "herd_stalled");
  has_line logs "SwSh herd 4: no progress in 3 chase steps"

let test_out_of_steps _ =
  let result, made, _ = herd ~max_steps:3 restless in
  assert_that (code result) (codes "herd_out_of_steps");
  assert_that (List.length made) (count 3)

let test_closed_pen_from_its_south_wall _ =
  let result, made, _ = herd ~south_wall:true [] in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       ([ Hold (180., 500); Hold (180., 500) ]
       @ List.filteri (fun i _ -> i < 6) empty_lane
       @ [
           Hold (180., 500); Hold (180., 500); Hold (180., 500); Hold (180., 500);
         ]))

let first n made = List.filteri (fun i _ -> i < n) made

let test_west_side_pushes_east_wool_west _ =
  (* One lane by the west wall. Before the wall is reached, wool is not
     chased. Then wool far east of the lane: the player goes to its east side
     in two aligns, pushes it west, and once it is within the lane chases it
     north as usual. *)
  let looks =
    [
      field [];
      field [ wool 1500. 300. ];
      field [];
      field [ wool 1500. 300. ];
      field [ wool 1050. 300. ];
      field [ wool 800. 575. ];
      field [ wool 700. 300. ];
    ]
  in
  let result, made, logs = herd ~side:Swsh_rules.West looks in
  assert_that (code result) (codes "ok");
  assert_that (first 6 made)
    (calls
       [
         Hold (270., 500);
         Hold (270., 500);
         Hold (90., 1200);
         Hold (90., 550);
         Hold (270., 500);
         Hold (299., 744);
       ]);
  has_line logs "SwSh herd 3 (sweep 1 (west side), lane 1 far wall"

let test_west_side_lanes_stay_west _ =
  let result, made, _ = herd ~side:Swsh_rules.West [] in
  assert_that (code result) (codes "ok");
  assert_that made (calls empty_lane)

let test_east_side_from_the_east_wall _ =
  (* The corner is the east wall, 1 s east; the lane is by it. *)
  let result, made, logs = herd ~side:Swsh_rules.East ~east_wall:1000. [] in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (List.init 4 (fun _ -> Hold (90., 500))
       @ List.filteri (fun i _ -> i >= 2) empty_lane));
  has_line logs "SwSh herd sweep 1 (east side): "

let test_east_side_pushes_west_wool_east _ =
  (* At the east wall, wool far west of the lane: the player heads west to
     get past it, to push it east. *)
  let looks =
    [
      field []; field []; field []; field []; field []; field [ wool 400. 300. ];
    ]
  in
  let _, made, _ = herd ~side:Swsh_rules.East ~east_wall:1000. looks in
  assert_that (first 5 made)
    (calls (List.init 4 (fun _ -> Hold (90., 500)) @ [ Hold (270., 1200) ]))

(* Wool in the lane ahead on the way north, then none for a while: the flock
   out of view mid-sweep. *)
let north_then_empty =
  [ field []; field []; field []; field [ wool 970. 400. ]; field []; field [] ]

let seventeen = { Swsh_readers.Wooloo_board.herded = 17; total = 20 }
let searched logs = List.exists (fun l -> contains "search" l) logs

(* The log lines up to the end of the first sweep. *)
let first_sweep logs =
  let rec upto = function
    | [] -> []
    | l :: rest ->
        if String.starts_with ~prefix:"SwSh herd sweep 1:" l then [ l ]
        else l :: upto rest
  in
  upto logs

(* The line after the first sweep's end. *)
let after_first_sweep logs = List.nth_opt logs (List.length (first_sweep logs))

let test_flock_out_of_view_mid_sweep_no_search _ =
  (* The board says 3 are left; the sweep goes on north as without a board. *)
  let _, with_board, logs = herd ~lanes:2 ~board:seventeen north_then_empty in
  let _, without, _ = herd ~lanes:2 north_then_empty in
  assert_that (first 7 with_board) (calls (first 7 without));
  assert_that (first 7 with_board)
    (calls
       [
         Hold (270., 500);
         Hold (270., 500);
         Hold (0., 500);
         Hold (0., 500);
         Hold (0., 500);
         Hold (0., 500);
         Hold (180., 500);
       ]);
  has_line logs "SwSh herd: board 17/20, 3 left.";
  assert_that (searched (first_sweep logs)) (equal_to false)

let test_empty_sweep_with_wool_left_searches _ =
  (* A whole sweep sees no wool, the board says 3 are left: sweep again from
     the south end, where the wool shows. *)
  let _, _, logs =
    herd ~board:seventeen
      ~south_wool:[ wool 960. 300. ]
      (List.init 12 (fun _ -> field []))
  in
  assert_that (after_first_sweep logs)
    (equal_to
       (Some
          "SwSh herd: search, 3 left and the sweep saw no wool: sweeping again \
           from the south end."));
  has_line logs "SwSh herd: wool in view, herding (3 left).";
  assert_that
    (List.exists (fun l -> contains "the pen is empty" l) logs)
    (equal_to false)

let test_board_stale_searches_south _ =
  (* The board stays at 17/20 for 60 looks while one Wooloo shows ahead: the
     herd searches, walking south without chasing it. *)
  let lone i = field [ wool (if i mod 2 = 0 then 900. else 1000.) 300. ] in
  let _, _, logs =
    herd ~max_steps:80 ~max_sweeps:20 ~board:seventeen (List.init 80 lone)
  in
  has_line logs
    "SwSh herd: search, 3 left and the board has not gained in 60 steps: \
     sweeping again from the south end.";
  let south = List.filter (contains "(sweep 2, start row") logs in
  assert_that (List.length south) (count 2);
  assert_that
    (List.for_all (contains "-> walk 180 deg 500 ms") south)
    (equal_to true);
  has_line logs "SwSh herd: wool in view, herding (3 left)."

let test_board_unread_herds_as_before _ =
  (* No board: a sweep with no wool ends the pen, with no search. *)
  let _, _, logs = herd [] in
  has_line logs "SwSh herd: the pen is empty";
  assert_that (searched logs) (equal_to false)

let test_ends_on_the_bales_cutscene _ =
  (* The cutscene's close-up is not the field, and ends the herd at once with
     no more moves. *)
  let falling = { off_field with pen = sight ~falling:true () } in
  let result, made, logs = herd [ field []; field []; falling ] in
  assert_that (code result) (codes "ok");
  assert_that made (calls [ Hold (270., 500) ]);
  has_line logs "SwSh herd: the bales fell (their cutscene) after 1 sweeps"

let test_ends_when_the_bales_fall _ =
  (* The bales show on the first step (the first look is the wait for the
     field); then the field shows the mat with no bales twice: the pen is done,
     whatever wool is still in view. *)
  let looks =
    [
      field [];
      field ~bales:true [];
      field ~mat_near:true [ wool 1300. 300. ];
      field ~mat_near:true [ wool 1300. 300. ];
    ]
  in
  let result, made, logs = herd looks in
  assert_that (code result) (codes "ok");
  assert_that (List.length made) (count 2);
  has_line logs "SwSh herd: the bales are gone, the mat in view after 1 sweeps"

let bales_then_gone =
  [
    field [];
    field ~bales:true [];
    field ~mat_near:true [];
    field ~mat_near:true [];
    field ~mat_near:true [];
  ]

let test_bales_gone_wool_left_herds_on _ =
  (* Bales seen, then missing with the mat near: the end, unless the board
     says 3 are left. *)
  let _, _, without = herd bales_then_gone in
  has_line without "SwSh herd: the bales are gone, the mat in view";
  let _, _, logs = herd ~board:seventeen bales_then_gone in
  assert_that
    (List.exists (fun l -> contains "the bales are gone" l) logs)
    (equal_to false)

let board_reads reads =
  List.fold_left
    (fun (t, lines) herded ->
      let t, line =
        Search.read t (Some { Swsh_readers.Wooloo_board.herded; total = 20 })
      in
      (t, lines @ Option.to_list line))
    (Search.start, []) reads

let test_board_gain_holds_at_once _ =
  (* 0, 14, 20: each read at or above the count held holds at once. *)
  let t, lines = board_reads [ 0; 14; 20 ] in
  assert_that (Search.left t) (equal_to (Some 0));
  assert_that lines
    (equal_to
       [
         "SwSh herd: board 0/20, 20 left.";
         "SwSh herd: board 14/20, 6 left.";
         "SwSh herd: board 20/20, 0 left.";
       ])

let test_board_drop_needs_two_reads _ =
  (* 5, then 3 once: still 5 held; 3 again: a drop read twice holds. *)
  let once, _ = board_reads [ 5; 3 ] in
  assert_that (Search.left once) (equal_to (Some 15));
  let twice, _ = board_reads [ 5; 3; 3 ] in
  assert_that (Search.left twice) (equal_to (Some 17))

let test_board_full_ends_the_pen _ =
  let full = { Swsh_readers.Wooloo_board.herded = 20; total = 20 } in
  let result, _, logs = herd ~board:full [ field []; field [] ] in
  assert_that (code result) (codes "ok");
  has_line logs "SwSh herd: the board reads 20/20 after 1 sweeps"

let test_bales_standing_keep_the_pen_open _ =
  (* Bales seen, then sweeps with no wool: not the end; the herd stalls. *)
  let result, _, logs = herd [ field []; field ~bales:true [] ] in
  assert_that (code result) (codes "herd_stalled");
  has_line logs "SwSh herd: no progress in 3 sweeps"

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
    ("wooloo_herd"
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
           "lane lines" >:: test_lane_lines;
           "start row at the last mat" >:: test_start_row_at_the_last_mat;
           "goal lines" >:: test_goal_lines;
           "pen end on the bales" >:: test_pen_end_on_the_bales;
           "pen end looking north" >:: test_pen_end_looking_north;
           "pen end on the cutscene" >:: test_pen_end_on_the_cutscene;
           "track matches" >:: test_track_matches;
           "progress" >:: test_progress_rolled_and_fewer;
           "progress blacklist" >:: test_progress_blacklist;
           "progress seen" >:: test_progress_seen;
           "empty pen" >:: test_empty_pen_ends_after_one_sweep;
           "lanes west to east" >:: test_lanes_west_to_east;
           "chase off the lane" >:: test_chases_wool_off_the_lane_then_resumes;
           "wool in the lane" >:: test_wool_in_the_lane_is_walked_not_chased;
           "far wool in the lane" >:: test_far_wool_in_the_lane_is_approached;
           "stays behind the flock" >:: test_stays_behind_the_flock;
           "battle cleared" >:: test_battle_is_cleared_and_herding_goes_on;
           "clearing fails" >:: test_clearing_fails;
           "field does not come back" >:: test_field_does_not_come_back;
           "first frame off field" >:: test_first_frame_off_field_fails;
           "unmoving wool" >:: test_unmoving_wool_does_not_keep_the_pen_open;
           "stalled after max sweeps" >:: test_stalls_after_max_sweeps;
           "out of steps" >:: test_out_of_steps;
           "closed pen" >:: test_closed_pen_from_its_south_wall;
           "bales fall" >:: test_ends_when_the_bales_fall;
           "bales gone, wool left: herd on"
           >:: test_bales_gone_wool_left_herds_on;
           "board 20/20 ends the pen" >:: test_board_full_ends_the_pen;
           "board gain holds at once" >:: test_board_gain_holds_at_once;
           "board drop needs two reads" >:: test_board_drop_needs_two_reads;
           "pen end: wool left" >:: test_pen_end_wool_left;
           "bales cutscene" >:: test_ends_on_the_bales_cutscene;
           "flock out of view mid-sweep: no search"
           >:: test_flock_out_of_view_mid_sweep_no_search;
           "board stale: search south" >:: test_board_stale_searches_south;
           "empty sweep, wool left: search"
           >:: test_empty_sweep_with_wool_left_searches;
           "board unread: herds as before" >:: test_board_unread_herds_as_before;
           "west side pushes west" >:: test_west_side_pushes_east_wool_west;
           "west side lanes" >:: test_west_side_lanes_stay_west;
           "east side corner" >:: test_east_side_from_the_east_wall;
           "east side pushes east" >:: test_east_side_pushes_west_wool_east;
           "bales standing" >:: test_bales_standing_keep_the_pen_open;
           "flock start frame" >:: test_flock_start_frame;
         ])
