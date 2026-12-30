open OUnit2
open Matchers
open Sv_ground_shape
open Made_up_scene

type move = Camera_move.t = {
  turn : float;
  tilted : float;
  way : float;
  dip : float;
  roll : float;
}
[@@deriving show, test_matcher]

let near = float_equal ~epsilon:0.003
let about = float_equal ~epsilon:0.01

(* The way from the older camera to the newer one, which stands right behind
   its player. *)
let way_from older =
  let right, ahead = camera_of older in
  Float.atan2 (-.right) (-.behind -. ahead)

(* The move and the run between this older picture and the newer one. *)
let finds ?(tilt = dip) (older : stand) _ =
  assert_that
    (Seen_points.read (shifts ~older ~tilt [ rock_beside ]))
    (is_some_and
       (all_of
          [
            field
              (fun (s : Seen_points.t) -> s.move)
              (match_move ~turn:(near (-.older.heading))
                 ~tilted:(near (older.tilt -. tilt))
                 ~way:(near (way_from older))
                 ~dip:(near tilt) ~roll:(near 0.));
            field (fun (s : Seen_points.t) -> fst s.ran) (about (-.older.right));
            field (fun (s : Seen_points.t) -> snd s.ran) (about (-.older.ahead));
            field
              (fun (s : Seen_points.t) -> s.share)
              (gt (module Float_ord) 0.95);
          ]))

let ran_towards way =
  { straight with right = -.ran *. sin way; ahead = -.ran *. cos way }

(* How far below the camera a point lies. *)
let below (p : Space.vector) = (p.y *. cos dip) +. (p.z *. sin dip)

let test_ground_lies_flat _ =
  assert_that
    (Seen_points.read (shifts []))
    (is_some_and
       (field
          (fun (s : Seen_points.t) -> List.map (fun (p, _) -> below p) s.points)
          (all_of [ not_ is_empty; each (about height) ])))

(* Down a slope under a camera that looks level: what moves is all low in the
   picture, and the rest too far to tell the way by. *)
let test_down_an_open_slope _ =
  let tilt = radians (-6.) in
  assert_that
    (Seen_points.read (shifts ~older:{ straight with tilt } ~tilt []))
    (is_some_and
       (all_of
          [
            field (fun (s : Seen_points.t) -> s.move.dip) (about tilt);
            field (fun (s : Seen_points.t) -> snd s.ran) (about ran);
          ]))

let suite =
  "camera move"
  >::: [
         "straight on" >:: finds straight;
         "the view turned right" >:: finds { straight with heading = -0.1 };
         "the view turned left" >:: finds { straight with heading = 0.1 };
         "the view came up" >:: finds ~tilt:(dip -. 0.03) straight;
         "the view went down" >:: finds ~tilt:(dip +. 0.03) straight;
         "ran to the right of the view" >:: finds (ran_towards 0.3);
         "ran to its left" >:: finds (ran_towards (-0.3));
         "turned right, running to the left"
         >:: finds { (ran_towards (-0.3)) with heading = -0.1 };
         "down an open slope" >:: test_down_an_open_slope;
         "level ground lies the camera's height below it"
         >:: test_ground_lies_flat;
       ]

let () = run_test_tt_main suite
