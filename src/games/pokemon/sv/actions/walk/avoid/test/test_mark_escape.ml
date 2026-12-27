(* Sv_avoid.Mark_escape: the turn planned from where a Pokémon that shows a "!"
   stands. The marks and places are made up. *)
open OUnit2
open Matchers
module Escape = Sv_avoid.Mark_escape
module Charge = Sv_avoid.Charge

let open_ground _ = Float.infinity
let straight deg ~after:_ = deg

let look ?(held = 0.) ?(off_line = 0.) ?(room = open_ground) ?(turn = straight)
    ?marked bearing : Escape.look =
  { bearing; marked; held; off_line; room; turn }

let noticed look =
  Escape.noticed Escape.calm ~restarted:0. ~t_ms:16. (Some look)

let plan look = Escape.plan (noticed look) ~restarted:0. ~t_ms:16.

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

let on_the_left : Sv_avoid.Overworld_camera.pokemon =
  { ahead = 0.95; side = -0.75 }

let on_the_right = { on_the_left with side = 0.75 }

(* The smallest turn that keeps clear of it: 15 does not. *)
let away_from_it _ =
  let runner : Charge.runner =
    { from = on_the_left; held = 0.; turn = straight }
  in
  assert_that
    (List.filter (Charge.clears runner) Sv_avoid.Held_dodge.sizes)
    (elements_are [ float_equal 30.; float_equal 45. ]);
  assert_that (plan (look ~marked:on_the_left (-22.))) (turn 30.);
  assert_that (plan (look ~marked:on_the_right 22.)) (turn (-30.))

(* 1.2 s ahead and almost in the way: no turn keeps clear of it, and the widest
   puts the battle off longest. *)
let near : Sv_avoid.Overworld_camera.pokemon = { ahead = 1.2; side = 0.13 }

let none_clears_puts_it_off _ =
  let runner : Charge.runner = { from = near; held = 0.; turn = straight } in
  let sizes = Sv_avoid.Held_dodge.sizes in
  let both_ways = List.map Float.neg sizes @ sizes in
  assert_that (List.filter (Charge.clears runner) both_ways) is_empty;
  assert_that (plan (look ~marked:near 6.)) (turn (-45.))

(* The widest is blocked: the next still puts it off. *)
let the_widest_blocked_the_next _ =
  let room deg = if deg = -45. then -1. else 1. in
  let marked : Sv_avoid.Overworld_camera.pokemon =
    { ahead = 1.2; side = 0.4 }
  in
  assert_that (plan (look ~marked 18.)) (turn (-45.));
  assert_that (plan (look ~room ~marked 18.)) (turn (-30.))

(* With no room beside the line every way is the line's: none puts it off. *)
let no_room_runs_on _ =
  let turn _ ~after:_ = 0. in
  assert_that (plan (look ~turn ~marked:near 6.)) runs_on

(* So near that it is there before a turn takes effect. *)
let no_time_won_runs_on _ =
  assert_that (plan (look ~marked:{ ahead = 0.42; side = 0.13 } 6.)) runs_on

let a_place_not_known_takes_the_widest _ =
  assert_that (plan (look 6.)) (turn (-45.))

let into_a_rock_is_not_turned _ =
  let room deg = if deg < 0. then -1. else 1. in
  assert_that (plan (look ~room 6.)) runs_on

(* A picture without the mark in between does not end the turn. *)
let one_picture_is_enough _ =
  let mark = Some (look 13.) in
  let t = Escape.noticed Escape.calm ~restarted:0. ~t_ms:53_842. mark in
  assert_that (Escape.plan t ~restarted:0. ~t_ms:53_842.) (turn (-45.));
  let t = Escape.noticed t ~restarted:0. ~t_ms:54_358. None in
  assert_that (Escape.plan t ~restarted:0. ~t_ms:54_768.) (turn (-45.))

let held_after_the_mark _ =
  let t = Escape.noticed (noticed (look 6.)) ~restarted:0. ~t_ms:33. None in
  assert_that (Escape.plan t ~restarted:0. ~t_ms:1500.) (turn (-45.));
  assert_that (Escape.plan t ~restarted:0. ~t_ms:1517.) is_none

(* The Pokémon comes nearer and nearer: the turn made is kept. *)
let kept_while_it_shows _ =
  let again t t_ms =
    Escape.noticed t ~restarted:0. ~t_ms (Some (look ~held:(-45.) 6.))
  in
  let t = List.fold_left again (noticed (look 6.)) [ 33.; 50.; 600. ] in
  assert_that (Escape.plan t ~restarted:0. ~t_ms:2100.) (turn (-45.));
  assert_that (Escape.plan t ~restarted:0. ~t_ms:2101.) is_none

(* The first turn that keeps clear of it is blocked. *)
let past_a_rock_too _ =
  let room deg = if deg = 30. then -0.1 else 0. in
  assert_that (plan (look ~room ~marked:on_the_left (-22.))) (turn 45.)

(* The way held until the turn begins counts: held 15 already, 15 is enough. *)
let from_the_turn_held _ =
  let marked : Sv_avoid.Overworld_camera.pokemon =
    { ahead = 0.6; side = -0.8 }
  in
  assert_that (plan (look ~marked (-53.))) (turn 30.);
  assert_that (plan (look ~held:15. ~marked (-53.))) (turn 15.)

(* Its place says which side it is on, not the mark over it. *)
let the_side_it_stands_on _ =
  assert_that (plan (look ~marked:on_the_left 5.)) (turn 30.);
  assert_that (plan (look ~held:30. 20.)) (turn 45.)

(* Behind and to the right of the unturned stick, but the walk runs 45 left: it
   is on the left of the way run. *)
let behind_the_way_run _ =
  let marked : Sv_avoid.Overworld_camera.pokemon =
    { ahead = -1.; side = 0.2 }
  in
  assert_that (plan (look ~held:(-45.) ~marked 169.)) (turn 15.)

let dead_ahead_back_over_the_line _ =
  assert_that (plan (look ~off_line:0.2 0.)) (turn (-45.));
  assert_that (plan (look ~off_line:(-0.2) 0.)) (turn 45.)

(* The turn is of the ground: the stick is turned 10 degrees meanwhile. *)
let kept_as_the_stick_turns _ =
  let t = Escape.noticed Escape.calm ~restarted:5. ~t_ms:16. (Some (look 6.)) in
  assert_that (Escape.plan t ~restarted:5. ~t_ms:16.) (turn (-45.));
  assert_that (Escape.plan t ~restarted:15. ~t_ms:16.) (turn (-55.));
  let t = Escape.noticed t ~restarted:15. ~t_ms:33. (Some (look 6.)) in
  assert_that (Escape.plan t ~restarted:15. ~t_ms:33.) (turn (-55.))

(* Turned left, away from the first, a mark shows on the left of the way run:
   near it, another's; far off it, not in the way. *)
let another_on_the_side_turned_to _ =
  let then_marked bearing =
    let t =
      Escape.noticed
        (noticed (look 6.))
        ~restarted:0. ~t_ms:33.
        (Some (look ~held:(-45.) bearing))
    in
    Escape.plan t ~restarted:0. ~t_ms:33.
  in
  assert_that (then_marked (-60.)) (turn 45.);
  assert_that (then_marked (-95.)) (turn (-45.))

(* Turned 15 left of a Pokémon on the right; then the stick itself turns 20
   left, so that the way run is 5 right of it. *)
let sides_as_the_stick_turns _ =
  let t = noticed (look ~marked:{ ahead = 2.2; side = 1.2 } 29.) in
  assert_that (Escape.plan t ~restarted:0. ~t_ms:16.) (turn (-15.));
  let then_seen ?marked bearing =
    let look = look ~held:5. ?marked bearing in
    let t = Escape.noticed t ~restarted:(-20.) ~t_ms:33. (Some look) in
    Escape.plan t ~restarted:(-20.) ~t_ms:33.
  in
  let same : Sv_avoid.Overworld_camera.pokemon =
    { ahead = 1.66; side = 1.88 }
  in
  assert_that (then_seen ~marked:same 49.) (turn 5.);
  assert_that (then_seen (-30.)) (turn 45.)

(* No turn was free: a mark on the other side changes nothing. *)
let running_on_is_kept _ =
  let blocked = noticed (look ~room:(fun _ -> -1.) 6.) in
  let t = Escape.noticed blocked ~restarted:0. ~t_ms:33. (Some (look (-20.))) in
  assert_that (Escape.plan t ~restarted:0. ~t_ms:33.) runs_on

let whether_it_turns _ =
  let turning t t_ms = Escape.turning t ~t_ms in
  let is = equal_to ~printer:string_of_bool in
  let blocked _ = -1. in
  assert_that (turning Escape.calm 16.) (is false);
  assert_that (turning (noticed (look 6.)) 16.) (is true);
  assert_that (turning (noticed (look 6.)) 1517.) (is false);
  assert_that (turning (noticed (look ~room:blocked 6.)) 16.) (is false)

let () =
  run_test_tt_main
    ("Sv_avoid.Mark_escape"
    >::: [
           "away from it" >:: away_from_it;
           "none clears it: the widest puts it off" >:: none_clears_puts_it_off;
           "the widest blocked: the next" >:: the_widest_blocked_the_next;
           "behind the way run" >:: behind_the_way_run;
           "running on is kept" >:: running_on_is_kept;
           "sides as the stick turns" >:: sides_as_the_stick_turns;
           "no room: run on" >:: no_room_runs_on;
           "no time won: run on" >:: no_time_won_runs_on;
           "its place not known: the widest"
           >:: a_place_not_known_takes_the_widest;
           "never into a rock" >:: into_a_rock_is_not_turned;
           "past a rock too" >:: past_a_rock_too;
           "from the turn held" >:: from_the_turn_held;
           "the side it stands on" >:: the_side_it_stands_on;
           "dead ahead: back over the line" >:: dead_ahead_back_over_the_line;
           "kept as the stick turns" >:: kept_as_the_stick_turns;
           "another on the side turned to" >:: another_on_the_side_turned_to;
           "whether it turns" >:: whether_it_turns;
           "one picture is enough" >:: one_picture_is_enough;
           "held after the mark" >:: held_after_the_mark;
           "kept while it shows" >:: kept_while_it_shows;
         ])
