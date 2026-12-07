(* Unit tests for Swsh_actions.Wooloo_pen_end, Wooloo_progress and
   Wooloo_search: the pen's end on its bales, progress and the blacklist, and
   the count board's reads. *)

open OUnit2
open Matchers
module Flock = Swsh_readers.Wooloo_flock
module Push = Swsh_actions.Wooloo_push
module Progress = Swsh_actions.Wooloo_progress
module Search = Swsh_actions.Wooloo_search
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

(* The pen's end. *)

let flag = equal_to ~printer:string_of_bool
let left = equal_to ~printer:(Option.fold ~none:"unread" ~some:string_of_int)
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
     cutscene does, seen before or not. *)
  let near t = Pen_end.note t (sight ~mat_near:true ()) in
  let seen = Pen_end.note Pen_end.start (sight ~bales:true ~mat_near:true ()) in
  assert_that (Pen_end.ended ~wool_left:true (near (near seen))) (reason None);
  assert_that
    (Pen_end.ended ~wool_left:true (Pen_end.note seen (sight ~falling:true ())))
    (reason (Some "the bales fell (their cutscene)"));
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
  assert_that
    (t.since_progress, t.sweeps_since_progress)
    (equal_to ~printer:(fun (a, b) -> Printf.sprintf "%d, %d" a b) (0, 0))

let test_progress_blacklist _ =
  let at : Push.point = { x = 1000.; y = 700. } in
  let rec sight t n =
    if n = 0 then t else sight (Progress.sighting t at) (n - 1)
  in
  let t = sight (Progress.moved Progress.start at ~pushing:false) 3 in
  assert_that (Progress.stuck t) (flag false);
  let t = Progress.sighting t at in
  assert_that (Progress.stuck t) (flag true);
  let t = Progress.avoid t ~step:5 at in
  assert_that (Progress.avoids t (wool 1080. 650.)) (flag true);
  assert_that (Progress.avoids t (wool 500. 300.)) (flag false);
  let t = Progress.expire t ~step:(5 + Progress.blacklist_steps) in
  assert_that (Progress.avoids t (wool 1000. 700.)) (flag false)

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
  let left_after reads = Search.left (fst (board_reads reads)) in
  assert_that (left_after [ 0 ]) (left (Some 20));
  assert_that (left_after [ 0; 14 ]) (left (Some 6));
  assert_that (left_after [ 0; 14; 20 ]) (left (Some 0))

let test_board_read_line _ =
  let _, lines = board_reads [ 14 ] in
  assert_that lines
    (equal_to ~printer:(String.concat " | ")
       [ "SwSh herd: board 14/20, 6 left." ])

let test_board_drop_needs_two_reads _ =
  (* 5, then 3 once: still 5 held; 3 again: a drop read twice holds. *)
  let once, _ = board_reads [ 5; 3 ] in
  assert_that (Search.left once) (left (Some 15));
  let twice, _ = board_reads [ 5; 3; 3 ] in
  assert_that (Search.left twice) (left (Some 17))

let () =
  run_test_tt_main
    ("wooloo_progress"
    >::: [
           "pen end on the bales" >:: test_pen_end_on_the_bales;
           "pen end looking north" >:: test_pen_end_looking_north;
           "progress" >:: test_progress_rolled_and_fewer;
           "progress blacklist" >:: test_progress_blacklist;
           "progress seen" >:: test_progress_seen;
           "board gain holds at once" >:: test_board_gain_holds_at_once;
           "board read line" >:: test_board_read_line;
           "board drop needs two reads" >:: test_board_drop_needs_two_reads;
           "pen end: wool left" >:: test_pen_end_wool_left;
         ])
