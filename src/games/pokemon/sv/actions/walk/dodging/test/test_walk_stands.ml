(* Sv_dodging.Walk_stands: which moves are run and which are stood through, and
   what is left of them after a battle. *)
open OUnit2
open Matchers
open Sv_dodging.Walk_stands

let move ?(camera = 0.) x y hold_ms : Sv_rules.Walk_args.stick_move =
  { x; y; right_stick = (camera, 0.); hold_ms; jump = false; dash = false }

let ahead = move 0. 1.
let aside = move 1. 0.
let still = move 0. 0.
let a_minute = still 60_000

type parts = t = private {
  runs_ms : int;
  stands : Sv_rules.Walk_args.stick_move list;
  standing : bool;
}
[@@deriving test_matcher]

let moves_are want =
  let show (m : Sv_rules.Walk_args.stick_move) =
    Printf.sprintf "(%g, %g) %d ms" m.x m.y m.hold_ms
  in
  equal_to ~printer:(fun moves -> String.concat "; " (List.map show moves)) want

let comes_to ~runs_ms ~stands ~standing ~runs (t, first) =
  assert_that t
    (match_parts
       ~runs_ms:(equal_to ~printer:string_of_int runs_ms)
       ~stands:(moves_are stands)
       ~standing:(equal_to ~printer:string_of_bool standing));
  assert_that first (moves_are runs)

(* Only the stands at the end are stood through; the camera may turn in one. *)
let the_last_stands_come_after _ =
  let turning = move ~camera:0.5 0. 0. 300 in
  runs_then_stands [ ahead 500; still 200; aside 400; turning; still 100 ]
  |> comes_to ~runs_ms:1_100
       ~stands:[ turning; still 100 ]
       ~standing:false
       ~runs:[ ahead 500; still 200; aside 400 ]

let only_stands _ =
  runs_then_stands [ still 200; still 100 ]
  |> comes_to ~runs_ms:300 ~stands:[] ~standing:true
       ~runs:[ still 200; still 100 ]

let a_way_asked_for_waits _ =
  then_waits [ ahead 500 ]
  |> comes_to ~runs_ms:500 ~stands:[ a_minute ] ~standing:false
       ~runs:[ ahead 500 ]

(* {1 After a flee} *)

let moves = [ ahead 1_000; aside 2_000 ]
let run_before = fst (runs_then_stands moves)

let what_is_left_is_run _ =
  after_flee run_before moves ~left:2_500
  |> comes_to ~runs_ms:2_500 ~stands:[ a_minute ] ~standing:false
       ~runs:[ ahead 500; aside 2_000 ]

let straight_on_for_the_rest_of_a_second _ =
  after_flee run_before moves ~left:300
  |> comes_to ~runs_ms:1_000 ~stands:[ a_minute ] ~standing:false
       ~runs:[ aside 300; ahead 700 ]

let just_a_second_is_enough _ =
  after_flee run_before moves ~left:1_000
  |> comes_to ~runs_ms:1_000 ~stands:[ a_minute ] ~standing:false
       ~runs:[ aside 1_000 ]

(* The battle cut a stand, or a run too short before one: a second of running
   comes before the stand, and the moves are all still there. *)
let runs_before_it_stands _ =
  let cut moves ~left = after_flee (fst (runs_then_stands moves)) moves ~left in
  let moves = [ ahead 500; still 2_000; aside 400 ] in
  cut moves ~left:2_400
  |> comes_to ~runs_ms:3_400 ~stands:[ a_minute ] ~standing:false
       ~runs:[ ahead 1_000; still 2_000; aside 400 ];
  cut moves ~left:2_700
  |> comes_to ~runs_ms:3_400 ~stands:[ a_minute ] ~standing:false
       ~runs:[ ahead 300; ahead 700; still 2_000; aside 400 ];
  cut [ ahead 500; still 3_000 ] ~left:3_000
  |> comes_to ~runs_ms:1_000
       ~stands:[ still 3_000; a_minute ]
       ~standing:false
       ~runs:[ ahead 1_000 ]

(* What it stood through is not run again. *)
let from_a_stand _ =
  after_flee (standing_now run_before) [ still 5_000 ] ~left:4_000
  |> comes_to ~runs_ms:1_000 ~stands:[ a_minute ] ~standing:false
       ~runs:[ ahead 1_000 ]

(* {1 The line has ended} *)

let the_stands_are_played _ =
  let t, _ = runs_then_stands [ ahead 500; still 200; still 100 ] in
  comes_to ~runs_ms:300 ~stands:[] ~standing:true ~runs:[] (standing_now t, [])

let () =
  run_test_tt_main
    ("walk stands"
    >::: [
           "the last stands come after" >:: the_last_stands_come_after;
           "only stands" >:: only_stands;
           "a way asked for waits" >:: a_way_asked_for_waits;
           "what is left is run" >:: what_is_left_is_run;
           "straight on for the rest of a second"
           >:: straight_on_for_the_rest_of_a_second;
           "just a second is enough" >:: just_a_second_is_enough;
           "runs before it stands" >:: runs_before_it_stands;
           "from a stand" >:: from_a_stand;
           "the stands are played" >:: the_stands_are_played;
         ])
