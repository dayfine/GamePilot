(* Sv_ways.Open_ground: where the middle of the open ground lies. *)
open OUnit2
open Matchers
open Made_up_legs
module Open_ground = Sv_ways.Open_ground
module Ways = Sv_ground_shape.Ways_ahead

(* Ways every 5 degrees about the camera, clear for 3.5 s but for these. *)
let picture ?(camera = 0.) ?(unlike = fun _ -> None) () : Shown.t =
  let way i : Ways.way =
    let turn = (float_of_int i *. 5.) -. 60. in
    let found, at = Option.value (unlike turn) ~default:(Ways.Clear, 3.5) in
    { turn; found; at }
  in
  let near : Shown.near =
    { at_ms = 0.; camera; ways = List.init 25 way; grass = 1. }
  in
  { nothing with near = Some near }

let toward ?(aim = 0.) ?(ahead = 0.) pictures =
  Open_ground.toward pictures ~aim ~ahead

let about ?(within = 0.5) heading =
  is_some_and (float_equal ~epsilon:within heading)

let test_too_little_ground_says_nothing _ =
  let unseen _ = Some (Ways.Unseen, 0.) in
  assert_that (toward []) is_none;
  assert_that (toward [ nothing ]) is_none;
  assert_that (toward [ picture ~unlike:unseen () ]) is_none

let test_open_all_round_is_the_aim _ =
  assert_that (toward [ picture () ]) (about 0.);
  assert_that (toward ~aim:20. [ picture () ]) (about ~within:5. 20.)

let test_away_from_a_rock_and_a_drop _ =
  let on_the_left found turn = if turn < 0. then Some (found, 0.8) else None in
  let beside found = toward [ picture ~unlike:(on_the_left found) () ] in
  assert_that (beside Ways.Blocked) (is_some_and (gt (module Float_ord) 10.));
  assert_that (beside Ways.Drop) (is_some_and (gt (module Float_ord) 10.))

let test_toward_the_ground_that_goes_on_farthest _ =
  let short turn = if turn < 0. then Some (Ways.Clear, 1.) else None in
  assert_that
    (toward [ picture ~unlike:short () ])
    (is_some_and (gt (module Float_ord) 10.))

(* Whichever way the camera looked, the same ground lies the same way. *)
let test_the_camera_does_not_matter _ =
  let rock camera turn =
    if turn +. camera < 0. then Some (Ways.Blocked, 0.8) else None
  in
  let seen camera = toward [ picture ~camera ~unlike:(rock camera) () ] in
  assert_that (seen 15.) (about ~within:3. (Option.get (seen 0.)))

let test_every_picture_counts _ =
  let left turn = if turn < 0. then Some (Ways.Blocked, 0.8) else None in
  let with_a_rock = picture ~unlike:left () in
  let one = Option.get (toward [ with_a_rock ]) in
  assert_that
    (toward [ with_a_rock; picture (); picture () ])
    (is_some_and
       (all_of [ gt (module Float_ord) 0.; lt (module Float_ord) one ]))

let () =
  run_test_tt_main
    ("open_ground"
    >::: [
           "too little ground says nothing"
           >:: test_too_little_ground_says_nothing;
           "open all round is the aim" >:: test_open_all_round_is_the_aim;
           "away from a rock and a drop" >:: test_away_from_a_rock_and_a_drop;
           "toward the ground that goes on farthest"
           >:: test_toward_the_ground_that_goes_on_farthest;
           "the camera does not matter" >:: test_the_camera_does_not_matter;
           "every picture counts" >:: test_every_picture_counts;
         ])
