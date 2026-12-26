(* Sv_walk.Mark_escape: the turn planned from where a Pokémon that shows a "!"
   stands. The marks and places are made up. *)
open OUnit2
open Matchers
module Escape = Sv_walk.Mark_escape
module Charge = Sv_walk.Charge

let mark_at x : Sv_readers.Alert_mark.mark =
  { x = x -. 8.; y = 300.; w = 16.; h = 60.; solid = 0.8; ring = 0.8 }

let open_ground _ = Float.infinity
let straight deg ~after:_ = deg

let look ?(held = 0.) ?(room = open_ground) ?(turn = straight) ?marked x :
    Escape.look =
  { mark = mark_at x; marked; held; off_line = 0.; room; turn }

(* What is planned once two pictures close together show the mark. *)
let noticed look =
  let t = Escape.noticed Escape.calm ~t_ms:0. (Some look) in
  Escape.noticed t ~t_ms:16. (Some look)

let plan look = Escape.plan (noticed look) ~t_ms:16.

let turn deg =
  is_some_and
    (matching ~msg:"not a turn"
       (function Escape.Turn deg -> Some deg | Run_on -> None)
       (float_equal deg))

let runs_on =
  is_some_and
    (matching ~msg:"not running on"
       (function Escape.Run_on -> Some () | Turn _ -> None)
       __)

let on_the_left : Sv_walk.Overworld_camera.pokemon =
  { ahead = 0.95; side = -0.75 }

let on_the_right = { on_the_left with side = 0.75 }

(* The smallest turn that keeps clear of it: 15 does not. *)
let away_from_it _ =
  let runner : Charge.runner =
    { from = on_the_left; held = 0.; turn = straight }
  in
  assert_that
    (List.filter (Charge.clears runner) Sv_walk.Held_dodge.sizes)
    (elements_are [ float_equal 30.; float_equal 45. ]);
  assert_that (plan (look ~marked:on_the_left 400.)) (turn 30.);
  assert_that (plan (look ~marked:on_the_right 1520.)) (turn (-30.))

(* 1.2 s ahead and almost in the way: no turn keeps clear of it, and the widest
   puts the battle off longest. *)
let near : Sv_walk.Overworld_camera.pokemon = { ahead = 1.2; side = 0.13 }

let none_clears_puts_it_off _ =
  let runner : Charge.runner = { from = near; held = 0.; turn = straight } in
  assert_that
    (List.filter (fun d -> Charge.clears runner (-.d)) Sv_walk.Held_dodge.sizes)
    is_empty;
  assert_that (plan (look ~marked:near 1100.)) (turn (-45.))

(* With no room beside the line every way is the line's: none puts it off. *)
let no_room_runs_on _ =
  let turn _ ~after:_ = 0. in
  assert_that (plan (look ~turn ~marked:near 1100.)) runs_on

(* So near that it is there before a turn takes effect. *)
let no_time_won_runs_on _ =
  assert_that (plan (look ~marked:{ ahead = 0.42; side = 0.13 } 1100.)) runs_on

let a_place_not_known_takes_the_widest _ =
  assert_that (plan (look 1100.)) (turn (-45.))

let into_a_rock_is_not_turned _ =
  let room deg = if deg < 0. then -1. else 1. in
  assert_that (plan (look ~room 1100.)) runs_on

let one_picture_is_not_a_mark _ =
  let t = Escape.noticed Escape.calm ~t_ms:0. (Some (look 1100.)) in
  assert_that (Escape.plan t ~t_ms:0.) is_none

let held_after_the_mark _ =
  let t = Escape.noticed (noticed (look 1100.)) ~t_ms:33. None in
  assert_that (Escape.plan t ~t_ms:1500.) (turn (-45.));
  assert_that (Escape.plan t ~t_ms:1517.) is_none

(* The Pokémon comes nearer and nearer: the turn made is kept. *)
let kept_while_it_shows _ =
  let again t t_ms = Escape.noticed t ~t_ms (Some (look ~held:(-45.) 1100.)) in
  let t = List.fold_left again (noticed (look 1100.)) [ 33.; 50.; 66. ] in
  assert_that (Escape.plan t ~t_ms:66.) (turn (-45.))

let () =
  run_test_tt_main
    ("Sv_walk.Mark_escape"
    >::: [
           "away from it" >:: away_from_it;
           "none clears it: the widest puts it off" >:: none_clears_puts_it_off;
           "no room: run on" >:: no_room_runs_on;
           "no time won: run on" >:: no_time_won_runs_on;
           "its place not known: the widest"
           >:: a_place_not_known_takes_the_widest;
           "never into a rock" >:: into_a_rock_is_not_turned;
           "one picture is not a mark" >:: one_picture_is_not_a_mark;
           "held after the mark" >:: held_after_the_mark;
           "kept while it shows" >:: kept_while_it_shows;
         ])
