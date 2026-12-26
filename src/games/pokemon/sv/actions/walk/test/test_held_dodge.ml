(* Sv_walk.Held_dodge: one turn held, and when it changes. The rooms of the
   walk's own way and of each turn are made up. *)
open OUnit2
open Matchers
module Held = Sv_walk.Held_dodge

(* The turn held after pictures of (ms, the own way's room, each turn's);
   [in_sight] is each turn's by the Pokémon read in the picture alone. *)
let held_through ?in_sight pictures =
  let next held (t_ms, own_way, room) =
    let in_sight = Option.value in_sight ~default:room in
    Held.next held ~t_ms ~own_way ~room ~in_sight
      ~in_front:(fun _ -> false)
      ~through:None
  in
  List.fold_left next None pictures |> Option.map (fun (t : Held.t) -> t.deg)

let turned want = is_some_and (float_equal want)
let right_only deg = if deg > 0. then 0.2 else -0.2
let left_only deg = if deg < 0. then 0.2 else -0.2
let all_meet_right deg = if deg < 0. then 0.2 else -0.5
let hardly_better_left deg = if deg < 0. then 0.05 else -0.35
let wide_right_only deg = if deg >= 45. then 0.2 else -0.2
let small_right_or_left deg = if deg >= 30. then -0.5 else 0.2
let in_way = -0.3
let clear_way = 0.5
let started = (0., in_way, right_only)

let cases =
  [
    ("none with the own way clear", [ (0., 0., right_only) ], is_none);
    ( "kept through a gap in the reading",
      [ started; (200., clear_way, right_only); (900., in_way, left_only) ],
      turned 15. );
    ( "over once the way is clear a while",
      [ started; (200., clear_way, right_only); (1300., clear_way, right_only) ],
      is_none );
    ( "to the other side when its own is blocked",
      [ started; (200., in_way, all_meet_right) ],
      turned (-15.) );
    ( "on its side when the other is hardly better",
      [ started; (200., in_way, hardly_better_left) ],
      turned 15. );
    ( "to a smaller turn of its own side",
      [ (0., in_way, wide_right_only); (200., in_way, small_right_or_left) ],
      turned 15. );
  ]

let case (name, pictures, want) =
  name >:: fun _ -> assert_that (held_through pictures) want

let no_change_of_side_for_one_out_of_sight _ =
  assert_that
    (held_through
       ~in_sight:(fun _ -> clear_way)
       [ started; (200., in_way, all_meet_right) ])
    (turned 15.)

let () =
  run_test_tt_main
    ("Sv_walk.Held_dodge"
    >::: [
           "held" >::: List.map case cases;
           "no change of side for one out of sight"
           >:: no_change_of_side_for_one_out_of_sight;
         ])
