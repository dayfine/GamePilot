(* Unit tests for Swsh_actions.Wooloo_herd: the herd's closed loop in a fake
   pen (walls, chases, sides, cleared screens, searches and the end). *)

open OUnit2
open Matchers
module Flock = Swsh_readers.Wooloo_flock
module Push = Swsh_actions.Wooloo_push
module Herd = Swsh_actions.Wooloo_herd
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

let count = equal_to ~printer:string_of_int

let sight ?(bales = false) ?(bales_far = false) ?(falling = false)
    ?(mat_near = false) () : Pen_end.sight =
  { bales; bales_far; falling; mat_near }

(* The herd in a fake pen: the player starts on the start row at the west
   wall; holds move it (ms of stick) up to the far wall 1 s north and the west
   wall. A hold that cannot move all the way stalls. *)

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
    ?side ?(east_wall = Float.infinity) ?(clear = fun () -> Ok ())
    ?(after = field []) ?board ?south_wool looks =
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
    | 180. -> go y Float.neg_infinity far_ms (-.ms)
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
    Herd.run
      ~limits:{ lanes; stall_steps; max_sweeps; max_steps }
      steps { side }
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

let searched logs = List.exists (fun l -> contains "search" l) logs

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
  (* No board read: no search. *)
  assert_that (searched logs) (equal_to false);
  (* The look that finds the sweep done is a ninth step. *)
  has_line logs "SwSh herd: the pen is empty after 1 sweeps, 9 steps";
  assert_that
    (Result.map
       (fun (s : Herd.summary) -> (s.sweeps, s.steps, s.cleared))
       result)
    (is_ok_and_holds (equal_to (1, 9, 0)))

(* The second lane, after the step east to its column: as the first. *)
let first_lane_north = List.filteri (fun i _ -> i >= 2) empty_lane

let test_lanes_west_to_east _ =
  let result, made, _ = herd ~lanes:2 [] in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (empty_lane @ [ Hold (90., 500); Hold (90., 500) ] @ first_lane_north))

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
     landed, nearest 475 px"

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

let test_east_side_from_the_east_wall _ =
  (* The corner is the east wall, 1 s east; the lane is by it. *)
  let result, made, logs = herd ~side:Swsh_rules.East ~east_wall:1000. [] in
  assert_that (code result) (codes "ok");
  assert_that made
    (calls
       (List.init 4 (fun _ -> Hold (90., 500))
       @ List.filteri (fun i _ -> i >= 2) empty_lane));
  has_line logs "SwSh herd sweep 1 (east side): "

(* Wool in the lane ahead on the way north, then none for a while: the flock
   out of view mid-sweep. *)
let north_then_empty =
  [ field []; field []; field []; field [ wool 970. 400. ]; field []; field [] ]

let seventeen = { Swsh_readers.Wooloo_board.herded = 17; total = 20 }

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
    (List.for_all (contains "; walk 180 deg 500 ms") south)
    (equal_to true);
  has_line logs "SwSh herd: wool in view, herding (3 left)."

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
  (* Bales seen, then missing with the mat near: not the end while the board
     says 3 are left. *)
  let _, _, logs = herd ~board:seventeen bales_then_gone in
  assert_that
    (List.exists (fun l -> contains "the bales are gone" l) logs)
    (equal_to false)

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

let () =
  run_test_tt_main
    ("wooloo_herd"
    >::: [
           "empty pen" >:: test_empty_pen_ends_after_one_sweep;
           "lanes west to east" >:: test_lanes_west_to_east;
           "chase off the lane" >:: test_chases_wool_off_the_lane_then_resumes;
           "wool in the lane" >:: test_wool_in_the_lane_is_walked_not_chased;
           "stays behind the flock" >:: test_stays_behind_the_flock;
           "battle cleared" >:: test_battle_is_cleared_and_herding_goes_on;
           "clearing fails" >:: test_clearing_fails;
           "field does not come back" >:: test_field_does_not_come_back;
           "first frame off field" >:: test_first_frame_off_field_fails;
           "unmoving wool" >:: test_unmoving_wool_does_not_keep_the_pen_open;
           "stalled after max sweeps" >:: test_stalls_after_max_sweeps;
           "out of steps" >:: test_out_of_steps;
           "bales fall" >:: test_ends_when_the_bales_fall;
           "bales gone, wool left: herd on"
           >:: test_bales_gone_wool_left_herds_on;
           "board 20/20 ends the pen" >:: test_board_full_ends_the_pen;
           "bales cutscene" >:: test_ends_on_the_bales_cutscene;
           "flock out of view mid-sweep: no search"
           >:: test_flock_out_of_view_mid_sweep_no_search;
           "board stale: search south" >:: test_board_stale_searches_south;
           "empty sweep, wool left: search"
           >:: test_empty_sweep_with_wool_left_searches;
           "west side pushes west" >:: test_west_side_pushes_east_wool_west;
           "east side corner" >:: test_east_side_from_the_east_wall;
           "bales standing" >:: test_bales_standing_keep_the_pen_open;
         ])
