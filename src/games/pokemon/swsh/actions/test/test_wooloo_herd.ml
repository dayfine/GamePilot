(* Unit tests for Swsh_actions.Wooloo_push, Wooloo_sweep, Wooloo_progress and
   Wooloo_herd: which Wooloo is herded and the move toward it, the order of a
   sweep's legs, progress and the blacklist, and the herd's loop over fake
   frames and walls (sweeps, the chase, sweeping again, the end on a lost
   field, stall and step limits). *)

open OUnit2
open Matchers
module Flock = Swsh_readers.Wooloo_flock
module Push = Swsh_actions.Wooloo_push
module Sweep = Swsh_actions.Wooloo_sweep
module Progress = Swsh_actions.Wooloo_progress
module Herd = Swsh_actions.Wooloo_herd

let wool ?(cut = false) ?(r = 40.) x y : Flock.blob =
  { kind = Wool; x; y; area = 3000.; radius = r; cut }

let player = Push.usual_player

type call = Hold of float * int | Wall of float | Control [@@deriving show]

let field ?player blobs : Herd.look = { on_field = true; wool = blobs; player }
let off_field : Herd.look = { on_field = false; wool = []; player = None }

(* How long a fake wall walk takes, unless [wall_time] says. *)
let wall_walk_ms = 1000.

(* Plays [looks] in turn, then [after] for ever; [control n] answers the n-th
   control check. Walls are where every wall walk ends. *)
let herd ?(control = fun _ -> true) ?(max_steps = 50) ?(stall_steps = 20)
    ?(lanes = 1) ?(max_sweeps = 3) ?(south_wall = false)
    ?(wall_time = fun _ -> wall_walk_ms) ?after looks =
  let looks = ref looks and calls = ref [] and clock = ref 0. in
  let checks = ref 0 and logs = ref [] in
  let record c = calls := c :: !calls in
  let steps : Herd.game_steps =
    {
      look =
        (fun () ->
          match (!looks, after) with
          | l :: rest, _ ->
              looks := rest;
              l
          | [], Some l -> l
          | [], None -> failwith "no more frames");
      hold =
        (fun ~heading_deg ~hold_ms ->
          record (Hold (heading_deg, hold_ms));
          clock := !clock +. float_of_int hold_ms;
          Ok ());
      walk_to_wall =
        (fun ~heading_deg ~max_ms:_ ->
          record (Wall heading_deg);
          clock := !clock +. wall_time heading_deg;
          Ok ());
      wait = (fun ms -> clock := !clock +. float_of_int ms);
      in_control =
        (fun () ->
          incr checks;
          record Control;
          control !checks);
      now = (fun () -> !clock);
      log = (fun line -> logs := line :: !logs);
    }
  in
  let result =
    Herd.run steps
      { max_steps; stall_steps; lanes; lane_ms = 1000; max_sweeps; south_wall }
  in
  (result, List.rev !calls, List.rev !logs)

let calls =
  equal_to ~printer:(fun l -> String.concat "; " (List.map show_call l))

let code = function
  | Ok (_ : Herd.summary) -> "ok"
  | Error (c : Engine_run.Failure.cause) -> c.code

let codes = equal_to ~printer:Fun.id
let count = equal_to ~printer:string_of_int

(* The first look finds the field; a one-lane sweep looks at its lane's start
   and end. From the start row: west to the wall, north to the wall (1 s), and
   back south 1 s less the 300 ms the stall takes at the wall. *)
let opening blobs = [ field blobs; field blobs; field blobs ]
let first_sweep = [ Wall 270.; Wall 0.; Hold (180., 700) ]

(* A sweep after the first finds the start row again by the west wall. *)
let back_to_start_row = [ Wall 270.; Wall 0.; Hold (180., 700) ]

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
  (* Well below it but 260 px east of it: 650 ms west into its column. *)
  assert_that (move_of (wool 700. 300.)) (moves ("align", 270., 650, 150));
  assert_that (move_of (wool 1300. 300.)) (moves ("align", 90., 850, 150));
  (* Within 45 px of its column: push north and let it roll. *)
  assert_that (move_of (wool 980. 300.)) (moves ("push", 0., 1200, 1200))

let test_hold_is_clamped _ =
  assert_that (Push.hold_for 10.) (equal_to ~printer:string_of_int 250);
  assert_that (Push.hold_for 2000.) (equal_to ~printer:string_of_int 1200)

let names legs =
  List.map (fun (l : Sweep.leg) -> Sweep.purpose_name l.purpose) legs

let open_legs ?start_row_ms lanes =
  Sweep.legs ~south_wall:false ~start_row_ms ~lanes ~lane_ms:1000 ~offset:false

let test_sweep_order _ =
  assert_that
    (names (open_legs 3))
    (equal_to ~printer:(String.concat ", ")
       [
         "west wall";
         "lane 1 north";
         "lane 1 south";
         "lane 1 east";
         "lane 2 north";
         "lane 2 south";
         "lane 2 east";
         "lane 3 north";
         "lane 3 south";
       ])

let test_later_sweep_finds_the_start_row _ =
  match open_legs ~start_row_ms:2200 1 with
  | west :: north :: back :: _ as legs ->
      assert_that (names legs)
        (equal_to ~printer:(String.concat ", ")
           [
             "west wall";
             "north by the west wall";
             "back to the start row";
             "lane 1 north";
             "lane 1 south";
           ]);
      assert_that
        (List.map
           (fun (l : Sweep.leg) -> (l.heading_deg, l.stop = Sweep.Wall))
           [ west; north ])
        (equal_to [ (270., true); (0., true) ]);
      assert_that
        (back.heading_deg, back.hold_ms, back.stop = Sweep.Timed)
        (equal_to (180., 2200, true));
      assert_that
        (List.map (fun (l : Sweep.leg) -> Sweep.at_start_row l.purpose) legs)
        (equal_to [ false; false; true; false; false ])
  | _ -> assert_failure "too few legs"

let test_south_wall_sweep _ =
  let legs =
    Sweep.legs ~south_wall:true ~start_row_ms:(Some 2200) ~lanes:1 ~lane_ms:1000
      ~offset:false
  in
  assert_that
    (List.map
       (fun (l : Sweep.leg) ->
         (Sweep.purpose_name l.purpose, l.heading_deg, l.stop = Sweep.Wall))
       legs)
    (equal_to
       [
         ("south wall", 180., true);
         ("west wall", 270., true);
         ("lane 1 north", 0., true);
         ("lane 1 south", 180., true);
       ])

let test_lanes_come_back_by_mirror _ =
  let stops =
    List.map (fun (l : Sweep.leg) -> (l.heading_deg, l.stop)) (open_legs 2)
  in
  assert_that stops
    (equal_to
       Sweep.
         [
           (270., Wall);
           (0., Wall);
           (180., Mirror);
           (90., Timed);
           (0., Wall);
           (180., Mirror);
         ]);
  assert_that (Sweep.back_ms ~walked_ms:2500.) (count 2200);
  assert_that (Sweep.back_ms ~walked_ms:100.) (count 0)

let test_offset_sweep_starts_half_a_lane_east _ =
  assert_that (Sweep.offset ~sweep:1) (equal_to false);
  assert_that (Sweep.offset ~sweep:2) (equal_to true);
  match
    Sweep.legs ~south_wall:false ~start_row_ms:None ~lanes:2 ~lane_ms:1000
      ~offset:true
  with
  | _ :: half :: _ ->
      assert_that
        (Sweep.purpose_name half.purpose)
        (equal_to ~printer:Fun.id "half a lane east");
      assert_that
        (half.heading_deg, half.hold_ms, half.stop = Sweep.Timed)
        (equal_to (90., 500, true))
  | _ -> assert_failure "too few legs"

let test_sweep_tally_lines _ =
  let t = Sweep.start_tally ~number:2 ~now:1000. in
  let t = Sweep.lane_started t ~now:1500. ~wool:6 in
  let t, line = Sweep.lane_ended t ~now:9000. ~lane:0 ~wool:4 in
  assert_that line
    (equal_to ~printer:Fun.id
       "SwSh herd sweep 2 (half a lane east), lane 1: 7.5 s, wool 6 -> 4.");
  let t = Sweep.lane_started t ~now:9500. ~wool:4 in
  let t, _ = Sweep.lane_ended t ~now:15000. ~lane:1 ~wool:1 in
  assert_that
    (Sweep.sweep_line t ~now:16000.)
    (equal_to ~printer:Fun.id
       "SwSh herd sweep 2 (half a lane east): 15.0 s, wool 6 -> 1.")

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

let has_line logs prefix =
  assert_that
    (List.exists (fun l -> String.starts_with ~prefix l) logs)
    (equal_to ~msg:prefix true)

let test_sweeps_then_chases_until_the_field_gives_way _ =
  let t = wool 980. 300. in
  let result, made, logs = herd (opening [ t ] @ [ field [ t ]; off_field ]) in
  assert_that made (calls (first_sweep @ [ Hold (0., 1200) ]));
  has_line logs "SwSh herd sweep 1, lane 1: 1.9 s, wool 1 -> 1.";
  has_line logs "SwSh herd sweep 1: lane 1 south, 180 deg, 700 ms asked";
  match result with
  | Ok summary ->
      assert_that
        (summary.steps, summary.pushes, summary.sweeps)
        (equal_to (1, 1, 1));
      assert_that summary.elapsed_ms (equal_to ~printer:string_of_float 5250.)
  | Error c -> assert_failure c.detail

let test_lanes_west_to_east _ =
  let result, made, logs =
    herd ~lanes:2 (opening [] @ [ field []; field []; off_field ])
  in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       [
         Wall 270.;
         Wall 0.;
         Hold (180., 700);
         Hold (90., 1000);
         Wall 0.;
         Hold (180., 700);
       ]);
  has_line logs "SwSh herd sweep 1, lane 2:"

let test_field_gives_way_mid_sweep _ =
  let result, made, _ = herd [ field []; off_field ] in
  assert_that (code result) (codes "ok");
  assert_that made (calls [ Wall 270. ])

let test_first_frame_off_field_fails _ =
  (* Polled every 250 ms for 5 s: 20 waits, then the 21st look fails. *)
  let result, made, _ = herd (List.init 21 (fun _ -> off_field)) in
  assert_that (code result) (codes "herd_no_field");
  assert_that made (calls [])

let test_waits_out_the_menu_fade _ =
  let t = wool 980. 300. in
  let result, made, _ =
    herd ([ off_field; off_field ] @ opening [ t ] @ [ field [ t ]; off_field ])
  in
  assert_that (code result) (codes "ok");
  assert_that made (calls (first_sweep @ [ Hold (0., 1200) ]))

let test_nothing_in_view_sweeps_again_from_the_south_wall _ =
  (* Nothing after the first sweep: check control and sweep again; from the
     start row a Wooloo is in view, so it is chased before the lanes. *)
  let t = wool 980. 300. in
  let looks = opening [] @ [ field []; field [ t ]; field [ t ]; off_field ] in
  let result, made, _ = herd looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls (first_sweep @ (Control :: back_to_start_row) @ [ Hold (0., 1200) ]))

let test_second_sweep_is_offset _ =
  (* Nothing from the start row either: the lanes again, half a lane east. *)
  let looks = opening [] @ [ field []; field []; field []; field [] ] in
  let result, made, _ = herd ~after:off_field looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (first_sweep
       @ (Control :: back_to_start_row)
       @ [ Hold (90., 500); Wall 0.; Hold (180., 700) ]))

let test_empty_field_without_control_ends _ =
  let result, made, _ =
    herd ~control:(fun _ -> false) (opening [] @ [ field [] ])
  in
  assert_that (code result) (codes "ok");
  assert_that made (calls (first_sweep @ [ Control ]))

let test_stalls_after_max_sweeps _ =
  (* Nothing anywhere: two sweeps, each followed by a control check, then the
     herd gives up. *)
  let result, made, _ = herd ~max_sweeps:2 ~after:(field []) [] in
  assert_that (code result) (codes "herd_stalled");
  assert_that (List.length (List.filter (fun c -> c = Control) made)) (count 2)

let test_blacklists_a_target_that_does_not_move _ =
  (* The bucket below the player at the south wall: four sidesteps leave it
     where it was, so its spot is ignored and the far sheep is herded. *)
  let bucket = wool ~r:30. 1000. 700. and sheep = wool 500. 300. in
  let looks =
    opening [ bucket ]
    @ List.init 5 (fun _ -> field [ bucket ])
    @ [ field [ bucket; sheep ]; off_field ]
  in
  let result, made, _ = herd looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (first_sweep
       @ List.init 4 (fun _ -> Hold (270., 500))
       @ [ Control; Hold (270., 1150) ]))

let test_blacklist_without_control_ends _ =
  let bucket = wool ~r:30. 1000. 700. in
  let control _ = false in
  let result, made, _ =
    herd ~control (opening [ bucket ] @ List.init 5 (fun _ -> field [ bucket ]))
  in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (first_sweep @ List.init 4 (fun _ -> Hold (270., 500)) @ [ Control ]))

(* A sheep that hops between two spots and never gets fewer or pushed. *)
let a = wool 1200. 560.
let c = wool 1250. 560.
let restless n = List.init n (fun i -> field [ (if i mod 2 = 0 then a else c) ])

let test_chase_without_progress_sweeps_again _ =
  let looks = opening [ a ] @ restless 3 @ [ field [ c ]; off_field ] in
  let result, made, _ = herd ~stall_steps:2 looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (first_sweep @ [ Hold (180., 287); Hold (180., 287) ] @ back_to_start_row))

let test_a_push_that_rolls_its_target_is_progress _ =
  (* The second push leaves its sheep where it was, the third finds it gone:
     the stall count starts over, so a limit of 2 is never passed. *)
  let t = wool 980. 300. in
  let looks =
    opening [ t ]
    @ [
        field [ t ];
        field [ wool 960. 310.; wool 400. 100. ];
        field [ wool 950. 200.; wool 300. 100. ];
        off_field;
      ]
  in
  let result, made, _ = herd ~stall_steps:2 looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls (first_sweep @ List.init 3 (fun _ -> Hold (0., 1200))))

let test_fewer_wool_is_progress _ =
  (* A sheep hopping between two spots below the player, two far ones: a frame
     with fewer wool than any before is progress; without it the herd sweeps
     again. *)
  let b = wool 300. 100. and d = wool 200. 100. in
  let looks third =
    opening [ a; b; d ]
    @ [ field [ a; b; d ]; field [ c; b; d ]; field third; field [ c; b ] ]
  in
  let swept made =
    List.mem (Wall 270.) (List.filteri (fun i _ -> i >= 3) made)
  in
  let result, made, _ = herd ~stall_steps:2 ~after:off_field (looks [ a; b ]) in
  assert_that (code result, swept made) (equal_to ("ok", false));
  let result, made, _ =
    herd ~stall_steps:2 ~after:off_field (looks [ a; b; d ])
  in
  assert_that (code result, swept made) (equal_to ("ok", true))

let test_mirrors_the_north_time _ =
  (* A hedge or the far end 2.5 s north: back south 2.2 s. *)
  let wall_time h = if h = 0. then 2500. else wall_walk_ms in
  let result, made, _ = herd ~wall_time (opening [] @ [ off_field ]) in
  assert_that (code result) (codes "ok");
  assert_that made (calls [ Wall 270.; Wall 0.; Hold (180., 2200) ])

let test_closed_pen_sweeps_from_its_south_wall _ =
  let t = wool 980. 300. in
  let lanes2 = opening [] @ [ field []; field []; off_field ] in
  let result, made, _ = herd ~south_wall:true ~lanes:2 lanes2 in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       [
         Wall 180.;
         Wall 270.;
         Wall 0.;
         Wall 180.;
         Hold (90., 1000);
         Wall 0.;
         Wall 180.;
       ]);
  (* Sweeping again, it looks from the south wall. *)
  let looks = opening [] @ [ field []; field [ t ]; field [ t ]; off_field ] in
  let result, made, _ = herd ~south_wall:true looks in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       [
         Wall 180.;
         Wall 270.;
         Wall 0.;
         Wall 180.;
         Control;
         Wall 180.;
         Hold (0., 1200);
       ])

let test_out_of_steps _ =
  let result, made, _ = herd ~max_steps:2 (opening [ a ] @ restless 3) in
  assert_that (code result) (codes "herd_out_of_steps");
  assert_that (List.length made) (count 5)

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
      let m = Push.move_toward ~player target in
      assert_that
        (Printf.sprintf "(%.0f, %.0f) %s" target.x target.y
           (Push.kind_name m.kind))
        (equal_to ~printer:Fun.id "(966, 340) push")

let () =
  run_test_tt_main
    ("wooloo_herd"
    >::: [
           "nearest skips cut and other kinds"
           >:: test_nearest_skips_cut_and_other_kinds;
           "avoided blob" >:: test_avoided_blob_is_not_a_target;
           "sidestep" >:: test_sidestep_out_of_its_column;
           "down" >:: test_down_below_the_target;
           "align then push" >:: test_align_then_push;
           "hold clamped" >:: test_hold_is_clamped;
           "sweep order" >:: test_sweep_order;
           "later sweep finds the start row"
           >:: test_later_sweep_finds_the_start_row;
           "south wall sweep" >:: test_south_wall_sweep;
           "lanes come back by mirror" >:: test_lanes_come_back_by_mirror;
           "offset sweep" >:: test_offset_sweep_starts_half_a_lane_east;
           "sweep tally lines" >:: test_sweep_tally_lines;
           "progress" >:: test_progress_rolled_and_fewer;
           "progress blacklist" >:: test_progress_blacklist;
           "sweep then chase"
           >:: test_sweeps_then_chases_until_the_field_gives_way;
           "lanes west to east" >:: test_lanes_west_to_east;
           "field gives way mid sweep" >:: test_field_gives_way_mid_sweep;
           "first frame off field" >:: test_first_frame_off_field_fails;
           "waits out the menu fade" >:: test_waits_out_the_menu_fade;
           "nothing in view sweeps again"
           >:: test_nothing_in_view_sweeps_again_from_the_south_wall;
           "second sweep offset" >:: test_second_sweep_is_offset;
           "empty without control" >:: test_empty_field_without_control_ends;
           "stalled after max sweeps" >:: test_stalls_after_max_sweeps;
           "blacklist" >:: test_blacklists_a_target_that_does_not_move;
           "blacklist without control" >:: test_blacklist_without_control_ends;
           "chase stall sweeps again"
           >:: test_chase_without_progress_sweeps_again;
           "rolled push is progress"
           >:: test_a_push_that_rolls_its_target_is_progress;
           "fewer wool is progress" >:: test_fewer_wool_is_progress;
           "mirrors the north time" >:: test_mirrors_the_north_time;
           "closed pen" >:: test_closed_pen_sweeps_from_its_south_wall;
           "out of steps" >:: test_out_of_steps;
           "flock start frame" >:: test_flock_start_frame;
         ])
