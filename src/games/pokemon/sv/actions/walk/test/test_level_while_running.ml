(* When a led walk's camera is levelled (Sv_walk.Level_while_running): on what
   recorded stretches of console walks showed (camera_levels.json), each
   run on straight ahead, then on made-up pictures. The recorded cameras do not
   answer: only what each picture asks for is looked at. *)

open OUnit2
open Matchers
module Level = Sv_walk.Level_while_running
module Source = Sv_walk.Way_source
module Sent = Sv_walk.Sent_sticks
module Args = Sv_rules.Walk_args
module Json = Yojson.Safe.Util

type picture = { at_ms : float; edge_row : float option; tilt : float option }

(* {1 A walk straight ahead} *)

let move ?(x = 0.) ?(right_stick = (0., 0.)) hold_ms : Args.stick_move =
  { x; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let sent moves =
  Sent.add Sent.none { asked_ms = 0.; from_ms = 0.; moves; turned = false }

let running = sent [ move 200_000 ]
let screen : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }

let shown t { at_ms; edge_row; tilt } =
  Option.iter (Level.tilt_read t ~taken_ms:at_ms) tilt;
  Level.saw t (Far_view_picture.shows ~at_ms ~edge_row)

let ask ?(sent = running) ?(battles = 0) ?(in_battle = false) t source t_ms =
  Level.source t source { t_ms; sent; battles; in_battle; stands_since = None }

let nothing _ = Source.Nothing_new

let way start_ms moves : Source.answer =
  Run { moves; worked_out = { asked_ms = start_ms; start_ms } }

(* It has set off for 200 s. *)
let on_the_way () = Level.make ~picture:screen ~opening:[ move 200_000 ]

type push = { start_ms : float; up : float; hold_ms : int }

let push_of : Source.answer -> push option = function
  | Nothing_new | Unknown _ | Give_up _ -> None
  | Run { moves; worked_out } ->
      let m =
        List.find (fun (m : Args.stick_move) -> m.right_stick <> (0., 0.)) moves
      in
      let start_ms = worked_out.start_ms in
      Some { start_ms; up = snd m.right_stick; hold_ms = m.hold_ms }

let pushes pictures =
  let t = on_the_way () in
  let answer (p : picture) =
    let p = { p with at_ms = p.at_ms +. 1_000. } in
    shown t p;
    push_of (ask t nothing p.at_ms)
  in
  List.filter_map answer pictures

(* {1 The recorded stretches} *)

let picture json =
  match Json.to_list json with
  | [ at; edge; tilt ] ->
      {
        at_ms = Json.to_number at;
        edge_row = Json.to_number_option edge;
        tilt = Json.to_number_option tilt;
      }
  | _ -> assert_failure "a picture is ms, edge, tilt"

let stretch what =
  Yojson.Safe.from_file "camera_levels.json"
  |> Json.member "stretches" |> Json.to_list
  |> List.find (fun s -> Json.to_string (Json.member "what" s) = what)
  |> Json.member "pictures" |> Json.to_list |> List.map picture

let asks_nothing what _ = assert_that (pushes (stretch what)) is_empty

(* It has to look up soon after the maps stop reading, and goes on as long as it
   is not answered. *)
let test_only_grass _ =
  let pushes = pushes (stretch "only grass after the river") in
  let first = List.hd pushes in
  assert_that first.start_ms (lt (module Float_ord) 8_500.);
  assert_that (List.length pushes) (gt (module Int_ord) 6);
  List.iter
    (fun push ->
      assert_that push.up (float_equal 0.35);
      assert_that push.hold_ms (lt (module Int_ord) 500))
    pushes

(* {1 Made-up pictures} *)

let row_of_top = 0.
let mid = 540.
let grass ?tilt ?(row = row_of_top) at_ms = { at_ms; edge_row = Some row; tilt }

(* So long after the start no map has read a picture. *)
let lost_ms = 6_000.

let test_rests_between_pushes _ =
  let starts =
    List.init 30 (fun i -> grass (lost_ms +. float_of_int (i * 100)))
    |> pushes
    |> List.map (fun p -> p.start_ms)
  in
  assert_that starts (elements_are [ float_equal 7_350.; float_equal 8_850. ])

(* Each picture read begins the wait anew. *)
let test_waits_while_places_are_read _ =
  let read_until until_ms =
    List.init 150 (fun i -> float_of_int (i * 100))
    |> List.map (fun at_ms ->
           if at_ms <= until_ms then grass ~tilt:38. at_ms else grass at_ms)
    |> pushes
  in
  assert_that (read_until 15_000.) is_empty;
  assert_that (List.hd (read_until 5_000.)).start_ms (float_equal 12_350.)

(* A turn of the way keeps its push and its time; the camera rises after it. *)
let test_a_turn_stays _ =
  let t = on_the_way () in
  shown t (grass 7_000.);
  let left = move ~right_stick:(-0.35, 0.) 200 in
  let on = ask t nothing 1_000. in
  assert_that (push_of on) is_none;
  match ask t (fun _ -> way 7_400. [ left; move 3_000 ]) 7_050. with
  | Run { moves = first :: risen :: rest; _ } ->
      assert_that first (equal_to left);
      assert_that risen.right_stick (equal_to (0., 0.35));
      assert_that rest
        (elements_are [ equal_to (move (3_000 - risen.hold_ms)) ])
  | _ -> assert_failure "no way"

(* What was sent since the picture has not shown yet: it is not asked twice. *)
let test_what_was_sent_counts _ =
  let t = on_the_way () in
  let sent =
    sent [ move 1_000; move ~right_stick:(0., 0.35) 300; move 9_000 ]
  in
  shown t (grass ~tilt:12. ~row:270. 1_000.);
  assert_that (push_of (ask ~sent t nothing 1_100.)) is_none

let test_a_battle_levels_it _ =
  let t = on_the_way () in
  shown t (grass 1_000.);
  assert_that (push_of (ask ~in_battle:true t nothing 1_050.)) is_none;
  let on = way 9_000. [ move 4_000 ] in
  (match ask ~battles:1 t (fun _ -> on) 8_900. with
  | Run { moves; _ } ->
      assert_that moves (elements_are [ equal_to (move 4_000) ])
  | _ -> assert_failure "no way");
  shown t (grass ~row:mid 9_500.);
  assert_that (push_of (ask ~battles:1 t nothing 9_600.)) is_none

let test_an_old_picture_tells_nothing _ =
  let t = on_the_way () in
  shown t (grass 7_000.);
  assert_that (push_of (ask t nothing 9_600.)) is_none

let () =
  run_test_tt_main
    ("level while running"
    >::: [
           "only grass" >:: test_only_grass;
           "down the slope and over its bank"
           >:: asks_nothing "down the slope and over its bank to the river";
           "level" >:: asks_nothing "level after the river";
           "from the start down the slope"
           >:: asks_nothing "from the start down the slope";
           "from the start down the slope, places read late"
           >:: asks_nothing "from the start down the slope, places read late";
           "waits while places are read" >:: test_waits_while_places_are_read;
           "rests between pushes" >:: test_rests_between_pushes;
           "a turn stays" >:: test_a_turn_stays;
           "what was sent counts" >:: test_what_was_sent_counts;
           "a battle levels it" >:: test_a_battle_levels_it;
           "an old picture" >:: test_an_old_picture_tells_nothing;
         ])
