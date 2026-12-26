(* Sv_walk.Steady_tilt: the camera's tilt from the width of the player's pack,
   picture by picture. The widths are of the kind the reader gives, wrong ones
   too. *)
open OUnit2
open Matchers
module Steady = Sv_walk.Steady_tilt

(* A picture every 0.1 s, each with the pack so many pixels wide. *)
let pictures widths =
  List.mapi (fun i w -> (100. *. float_of_int i, Some w)) widths

let tilt_after pictures =
  List.fold_left
    (fun camera (t_ms, width) -> Steady.seen camera ~t_ms width)
    Steady.unread pictures
  |> Steady.tilt

let degrees want = is_some_and (float_equal ~epsilon:0.5 want)

let too_few_pictures _ =
  assert_that (tilt_after (pictures [ 45.; 45. ])) is_none

let small_and_unsteady _ =
  assert_that
    (tilt_after
       (pictures [ 21.; 27.; 45.; 27.; 30.; 30.; 27.; 24.; 39.; 27.; 24.; 24. ]))
    (degrees 43.)

let looking_down _ =
  assert_that
    (tilt_after (pictures [ 46.; 52.; 42.; 48.; 52.; 50.; 50.; 42. ]))
    (degrees 28.)

let looking_nearly_level _ =
  assert_that
    (tilt_after
       (pictures
          [ 50.; 42.; 63.; 76.; 72.; 72.; 69.; 90.; 69.; 82.; 76.; 74.; 74. ]))
    (degrees 8.)

(* The camera stays: beside a big red Pokémon the pack reads too wide twice, and
   the pictures between show none. *)
let a_few_wrong_widths_tilt_nothing _ =
  let right =
    [ (0., Some 42.); (33., Some 46.); (336., Some 45.); (703., Some 40.) ]
  and wrong =
    [ (735., Some 71.); (1072., None); (1104., None); (1423., Some 67.) ]
  in
  assert_that
    (tilt_after (right @ wrong))
    (equal_to ~printer:[%show: float option] (tilt_after right))

(* A picture every 0.4 s puts three in a second: they still say it moved. *)
let a_few_widths_alike_tilt _ =
  let picture i = (400. *. float_of_int i, Some (if i < 4 then 42. else 67.)) in
  assert_that (tilt_after (List.init 8 picture)) (degrees 14.)

let () =
  run_test_tt_main
    ("Sv_walk.Steady_tilt"
    >::: [
           "too few pictures" >:: too_few_pictures;
           "small and unsteady" >:: small_and_unsteady;
           "looking down" >:: looking_down;
           "looking nearly level" >:: looking_nearly_level;
           "a few wrong widths tilt nothing" >:: a_few_wrong_widths_tilt_nothing;
           "a few widths alike tilt" >:: a_few_widths_alike_tilt;
         ])
