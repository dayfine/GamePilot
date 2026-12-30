open OUnit2
open Matchers
open Made_up_legs
module Beside = Sv_ways.Wall_beside
module Ways = Sv_ground_shape.Ways_ahead

let is = float_equal ~epsilon:0.01

let on_the_right : Sv_rules.Route_legs.beside =
  { left = None; right = Some Wall }

let on_the_left : Sv_rules.Route_legs.beside =
  { left = Some Wall; right = None }

(* Clear ground all round, but for a wall from one turn to another. *)
let ground ?(found = Ways.Blocked) ?wall at_ms : Shown.near =
  let way turn : Ways.way =
    match wall with
    | Some (from, until, at) when turn >= from && turn <= until ->
        { turn; found; at }
    | Some _ | None -> { turn; found = Clear; at = 3.5 }
  in
  let ways = List.init 25 (fun i -> way ((float_of_int i *. 5.) -. 60.)) in
  { at_ms; camera = 0.; ways; grass = 0. }

let walls : Shown.walls = { on_left = Some (-20.); on_right = Some 20. }

(* After grounds with these walls, 400 ms apart, the wall's end in view. *)
let after ?(walls = walls) ?(camera = 0.) ?found grounds =
  let look t (i, wall) =
    let at_ms = 400. *. float_of_int i in
    let near = Some (ground ?found ?wall at_ms) in
    Beside.look t { nothing with at_ms; camera; walls; near }
  in
  List.fold_left look Beside.start (List.mapi (fun i wall -> (i, wall)) grounds)

let times n wall = List.init n (fun _ -> wall)
let strayed = times 5 None
let near_by = Some (30., 60., 2.9)

let test_back_to_the_wall _ =
  let t = after strayed in
  assert_that (Beside.heading t on_the_right ~lead:0.) (is 30.);
  assert_that (Beside.heading t on_the_left ~lead:0.) (is (-30.));
  let t = after ~camera:(-170.) strayed in
  assert_that (Beside.heading t on_the_right ~lead:(-170.)) (is (-140.));
  assert_that (Beside.heading t on_the_left ~lead:(-170.)) (is 160.)

let goes_on ?(beside = on_the_right) ?(lead = 0.) t _ =
  assert_that (Beside.heading t beside ~lead) (is lead)

let test_beside_the_wall _ =
  let runs ?(beside = on_the_right) ?(lead = 0.) wall =
    Beside.heading (after (times 5 (Some wall))) beside ~lead
  in
  assert_that (runs (50., 60., 2.9)) (is 15.);
  assert_that (runs (50., 60., 2.9) ~lead:20.) (is 20.);
  assert_that (runs (30., 60., 2.9) ~lead:(-20.)) (is (-5.));
  (* Its near end a little across the way. *)
  assert_that (runs (-20., 60., 2.9) ~lead:(-70.)) (is (-55.));
  assert_that (runs (-60., -50., 2.9) ~beside:on_the_left) (is (-15.))

(* Where the wall began, by where the camera looked then. *)
let test_the_camera_turned _ =
  let t = after (times 5 (Some (50., 60., 2.9))) in
  let t = Beside.look t { nothing with at_ms = 1_700.; camera = 30.; walls } in
  assert_that (Beside.heading t on_the_right ~lead:0.) (is 15.)

let test_only_a_wall _ =
  let t = after ~found:Drop (times 5 near_by) in
  assert_that (Beside.heading t on_the_right ~lead:0.) (is 30.)

let test_most_of_the_last _ =
  let heading grounds = Beside.heading (after grounds) on_the_right ~lead:0. in
  assert_that (heading (times 5 near_by @ times 2 None)) (is 0.);
  assert_that (heading (times 5 near_by @ times 3 None)) (is 30.);
  assert_that (heading (times 5 None @ times 3 near_by)) (is 0.)

let test_the_same_ground_again _ =
  let look at_ms = { nothing with at_ms; walls; near = Some (ground 0.) } in
  let t =
    List.map look [ 0.; 100.; 200. ] |> List.fold_left Beside.look Beside.start
  in
  assert_that (Beside.heading t on_the_right ~lead:0.) (is 0.)

(* So long after the last ground or wall read, the other read on. *)
let later ms look_then =
  Beside.look (after strayed) { look_then with Shown.at_ms = 1_600. +. ms }

let test_old_news _ =
  let heading t = Beside.heading t on_the_right ~lead:0. in
  let no_ground = { nothing with walls } in
  assert_that (heading (later 900. nothing)) (is 30.);
  assert_that (heading (later 1_100. nothing)) (is 0.);
  assert_that (heading (later 1_500. no_ground)) (is 30.);
  assert_that (heading (later 2_000. no_ground)) (is 0.)

let suite =
  "the wall beside"
  >::: [
         "back to the wall" >:: test_back_to_the_wall;
         "ground that falls away is no wall" >:: test_only_a_wall;
         "beside the wall" >:: test_beside_the_wall;
         "the camera turned" >:: test_the_camera_turned;
         "a wall close by" >:: goes_on (after (times 5 near_by));
         ( "a wall on the other side" >:: fun _ ->
           let t = after (times 5 (Some (-60., -35., 2.))) in
           assert_that (Beside.heading t on_the_right ~lead:0.) (is 30.) );
         ( "a wall further off" >:: fun _ ->
           let t = after (times 5 (Some (30., 60., 3.1))) in
           assert_that (Beside.heading t on_the_right ~lead:0.) (is 30.) );
         "a leg with no wall"
         >:: goes_on ~beside:{ left = Some River; right = None } (after strayed);
         "a wall on each side"
         >:: goes_on
               ~beside:{ left = Some Wall; right = Some Wall }
               (after strayed);
         "no wall read"
         >:: goes_on (after ~walls:{ on_left = None; on_right = None } strayed);
         "the leg turns there by itself" >:: goes_on ~lead:5. (after strayed);
         "too few grounds" >:: goes_on (after (times 2 None));
         "most of the last grounds" >:: test_most_of_the_last;
         "the same ground again" >:: test_the_same_ground_again;
         "old news" >:: test_old_news;
       ]

let () = run_test_tt_main suite
