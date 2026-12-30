(* Sv_walk_live.Picture_on_ground: made-up boxes in the picture of a camera that
   looks down by 30 degrees, as places on the ground from the player. *)
open OUnit2
open Matchers
module Ground = Sv_walk_live.Picture_on_ground
module Marked = Sv_walk_live.Marked_pokemon
module Things = Sv_avoid.Things_seen
module Camera = Sv_walk_live.Tilted_camera

type place = Sv_avoid.Overworld_camera.pokemon = { ahead : float; side : float }
[@@deriving test_matcher, show]

type look = Sv_avoid.Free_way.look = {
  left_blocked : bool;
  right_blocked : bool;
}
[@@deriving test_matcher, show]

let is want = equal_to ~printer:string_of_bool want
let tilt = 30.

(* On the ground straight ahead, and as large at the right of it. *)
let ahead : Sv_readers.Overworld_pokemon.sighting =
  { x = 930.; y = 540.; w = 60.; h = 60.; grass = 0.8 }

let at_the_right = { ahead with x = 1330. }

let over (s : Sv_readers.Overworld_pokemon.sighting) :
    Sv_readers.Alert_mark.mark =
  {
    x = s.x +. (s.w /. 2.) -. 10.;
    y = s.y -. 40.;
    w = 20.;
    h = 40.;
    solid = 0.9;
    ring = 0.9;
  }

let asking (x, y) : Sv_readers.Curious_mark.mark =
  { x; y; w = 38.; h = 44.; solid = 0.4; ring = 0.35 }

let near v = float_equal ~epsilon:0.001 v
let at (p : place) = match_place ~ahead:(near p.ahead) ~side:(near p.side)
let place_of ?(tilt = tilt) box = at (Camera.ground_position ~tilt box)

let each_kind_has_its_list _ =
  let things =
    Ground.things ~tilt ~pokemon:[ ahead ] ~doubtful:[ at_the_right ] ()
  in
  assert_that things.pokemon (elements_are [ place_of ahead ]);
  assert_that things.doubtful (elements_are [ place_of at_the_right ]);
  assert_that things.certain is_empty

let nothing_read_is_nothing_seen _ =
  let things = Ground.things ~tilt () in
  assert_that things.pokemon is_empty;
  assert_that things.certain is_empty;
  assert_that things.doubtful is_empty;
  assert_that things.alert is_none;
  assert_that things.sides is_none

(* A camera that looks farther down shows the same pixels nearer. *)
let placed_by_the_tilt _ =
  let seen_at tilt = (Ground.things ~tilt ~pokemon:[ ahead ] ()).pokemon in
  assert_that (seen_at 14.) (elements_are [ place_of ~tilt:14. ahead ]);
  assert_that (List.hd (seen_at tilt)).ahead
    (lt (module Float_ord) (List.hd (seen_at 14.)).ahead)

let alerts ?pokemon marks bearing under =
  assert_that (Ground.things ~tilt ?pokemon ~marks ()).alert
    (is_some_and
       (all_of
          [
            field
              (fun (a : Things.alert) -> a.bearing_deg)
              (float_equal ~epsilon:0.01 bearing);
            field (fun (a : Things.alert) -> a.under) under;
          ]))

let the_first_mark_is_the_alert _ =
  (* 400 pixels to the right by a focal length of 1260. *)
  alerts ~pokemon:[ ahead; at_the_right ]
    [ over at_the_right; over ahead ]
    17.613
    (is_some_and (place_of at_the_right))

let an_alert_over_none_read _ = alerts [ over ahead ] 0. is_none

let a_question_mark_shows_one_for_certain _ =
  let mark = asking (941., 490.) in
  let certain pokemon =
    (Ground.things ~tilt ~pokemon ~curious:[ mark ] ()).certain
  in
  let under_it = Marked.under_curious ~tilt [] mark |> Option.get in
  assert_that (certain []) (elements_are [ at under_it ]);
  assert_that (certain [ ahead ]) is_empty

(* Near enough to be told by its feet, on level ground and on ground that falls. *)
let a_question_mark_downhill_is_farther_off _ =
  let mark = asking (941., 540.) in
  let x, _ = Sv_readers.Curious_mark.centre mark in
  let feet = (x, mark.y +. (2. *. mark.h)) in
  let certain downhill =
    (Ground.things ~downhill ~tilt ~curious:[ mark ] ()).certain
  in
  let on_ground downhill =
    Camera.on_ground ~downhill ~tilt feet |> Option.get
  in
  assert_that (certain false) (elements_are [ at (on_ground false) ]);
  assert_that (certain true) (elements_are [ at (on_ground true) ]);
  assert_that (on_ground true).ahead
    (gt (module Float_ord) ((on_ground false).ahead +. 0.1))

let the_ground_tells_its_blocked_sides _ =
  let sides left_hazard right_hazard =
    let read : Sv_readers.Walkable_ground.reading =
      {
        left = 0.1;
        centre = 0.6;
        right = 0.85;
        left_hazard;
        right_hazard;
        player_anchor = 0.01;
      }
    in
    (Ground.things ~tilt ~walkable_ground:read ()).sides
  in
  assert_that (sides true false)
    (is_some_and (match_look ~left_blocked:(is true) ~right_blocked:(is false)));
  assert_that (sides false true)
    (is_some_and (match_look ~left_blocked:(is false) ~right_blocked:(is true)))

let the_ground_keeps_its_sides _ =
  let read : Sv_readers.Walkable_ground.reading =
    {
      left = 0.1;
      centre = 0.6;
      right = 0.85;
      left_hazard = true;
      right_hazard = false;
      player_anchor = 0.01;
    }
  in
  let ground = Ground.ground read in
  assert_that ground.left_walkable (near 0.1);
  assert_that ground.center_walkable (near 0.6);
  assert_that ground.right_walkable (near 0.85);
  assert_that ground.left_hazard (is true);
  assert_that ground.right_hazard (is false)

let () =
  run_test_tt_main
    ("Sv_walk_live.Picture_on_ground"
    >::: [
           "each kind has its list" >:: each_kind_has_its_list;
           "nothing read is nothing seen" >:: nothing_read_is_nothing_seen;
           "placed by the tilt" >:: placed_by_the_tilt;
           "the first mark is the alert" >:: the_first_mark_is_the_alert;
           "an alert over none read" >:: an_alert_over_none_read;
           "a question mark shows one for certain"
           >:: a_question_mark_shows_one_for_certain;
           "a question mark downhill is farther off"
           >:: a_question_mark_downhill_is_farther_off;
           "the ground tells its blocked sides"
           >:: the_ground_tells_its_blocked_sides;
           "the ground keeps its sides" >:: the_ground_keeps_its_sides;
         ])
