(* The Day Care egg's step route: leg ends on pokefirered's Four Island tiles,
   step totals, and the walk over fake game steps. *)

open OUnit2
open Matchers
open Frlg_actions
module R = Daycare_step_route
module D = Grid_geometry.Direction

let door = (12, 14)
let lap_start = (18, 14)
let total legs = List.fold_left (fun n (l : R.leg) -> n + l.tiles) 0 legs
let int = equal_to ~printer:string_of_int
let bool = equal_to ~printer:string_of_bool
let string = equal_to ~printer:Fun.id
let show_tile (x, y) = Printf.sprintf "(%d, %d)" x y
let tile = equal_to ~printer:show_tile

let show_leg (l : R.leg) =
  Printf.sprintf "%s %d%s" (D.name l.direction) l.tiles
    (if l.to_wall then " to wall" else "")

let leg_is = equal_to ~printer:show_leg

let show_move = function
  | R.Walk l -> "walk " ^ show_leg l
  | Tap_ahead l -> "tap ahead " ^ show_leg l
  | Ride l -> "ride " ^ show_leg l
  | Leave_house -> "leave house"
  | Reenter_house -> "reenter house"
  | Mount_bike -> "mount bike"

let move_is = equal_to ~printer:show_move

(* Each leg's end. *)
let ends start legs =
  List.rev
    (snd
       (List.fold_left
          (fun (at, acc) leg ->
            let next = R.ends_at at [ leg ] in
            (next, next :: acc))
          (start, []) legs))

let lap_corners =
  [
    (18, 16); (28, 16); (28, 23); (30, 23); (30, 22); (9, 22); (9, 14); (18, 14);
  ]

let legs_tests =
  [
    ("the house exit counts 5" >:: fun _ -> assert_that R.house_steps (int 5));
    ( "the door leg ends at the lap's start" >:: fun _ ->
      assert_that (R.ends_at door [ R.door_leg ]) (tile lap_start) );
    ("a lap is 60 steps" >:: fun _ -> assert_that (total R.lap) (int 60));
    ("a filler is 44 steps" >:: fun _ -> assert_that (total R.filler) (int 44));
    ( "a lap comes back to its start" >:: fun _ ->
      assert_that (R.ends_at lap_start R.lap) (tile lap_start) );
    ( "the lap's corners" >:: fun _ ->
      assert_that (ends lap_start R.lap)
        (elements_are (List.map tile lap_corners)) );
    ( "a filler comes back to (9, 22)" >:: fun _ ->
      assert_that (R.ends_at (9, 22) R.filler) (tile (9, 22)) );
    ( "every outside leg ends at a wall" >:: fun _ ->
      assert_that
        (List.map (fun (l : R.leg) -> l.to_wall) (R.lap @ R.filler))
        (each (bool true)) );
  ]

let ride_legs moves =
  List.filter_map (function R.Ride l -> Some l | _ -> None) moves

let leg d n : R.leg = { direction = d; tiles = n; to_wall = true }

(* The prep's rides after the house, leg by leg. *)
let prep_rides =
  let open D in
  let lap_to_w21 =
    [
      leg South 2;
      leg East 10;
      leg South 7;
      leg East 2;
      leg North 1;
      leg West 21;
    ]
  in
  let lap_end = [ leg North 8; leg East 9 ] in
  [ leg East 6 ]
  @ lap_to_w21 @ lap_end @ lap_to_w21 @ lap_end @ lap_to_w21
  @ [ leg East 22; leg West 22 ]
  @ lap_end
  @ [ leg South 2; leg East 10; leg South 7 ]

let prep_route = lazy (Result.get_ok (R.route ~steps:R.prep_steps))
let ride_on = lazy (Result.get_ok (R.route_on ~steps:2575))

let kind = function
  | R.Walk _ -> "walk"
  | Tap_ahead _ -> "tap ahead"
  | Ride _ -> "ride"
  | Leave_house -> "leave house"
  | Reenter_house -> "reenter house"
  | Mount_bike -> "mount bike"

let first n l = List.filteri (fun i _ -> i < n) l

let route_tests =
  [
    ( "the prep's route counts 254" >:: fun _ ->
      assert_that (R.steps (Lazy.force prep_route)) (int 254) );
    ( "the prep's rides" >:: fun _ ->
      assert_that
        (ride_legs (Lazy.force prep_route))
        (elements_are (List.map leg_is prep_rides)) );
    ( "the prep's rides end at (28, 23)" >:: fun _ ->
      assert_that
        (R.ends_at door (ride_legs (Lazy.force prep_route)))
        (tile (28, 23)) );
    ( "the roll leg ends against the mailbox" >:: fun _ ->
      assert_that (R.ends_at (28, 23) [ R.roll_leg ]) (tile (30, 23)) );
    ( "the house first, then the bike" >:: fun _ ->
      assert_that
        (List.map kind (first 4 (Lazy.force prep_route)))
        (elements_are
           [
             string "walk";
             string "walk";
             string "leave house";
             string "mount bike";
           ]) );
    ( "a count no leg ends on is refused" >:: fun _ ->
      assert_that (R.route ~steps:12) is_error );
    ( "a count below the house exit is refused" >:: fun _ ->
      assert_that (R.route ~steps:3) is_error );
    ( "riding on to 2575 counts 2321" >:: fun _ ->
      assert_that (R.steps (Lazy.force ride_on)) (int (2575 - 254)) );
    ( "riding on ends at the lap's start" >:: fun _ ->
      assert_that
        (R.ends_at (28, 23) (ride_legs (Lazy.force ride_on)))
        (tile lap_start) );
    ( "riding on starts east" >:: fun _ ->
      assert_that
        (D.name (List.hd (ride_legs (Lazy.force ride_on))).direction)
        (string (D.name D.East)) );
    ( "riding on from the prep's own count is refused" >:: fun _ ->
      assert_that (R.route_on ~steps:254) is_error );
  ]

(* A fake: steps counted, and a box on the leg where step [box_at] falls. *)
let fake ?(door = true) ?(back_in = true) ~box_at calls =
  let counted = ref 0 in
  let leg_steps (leg : R.leg) =
    counted := !counted + leg.tiles;
    !counted
  in
  let to_wall leg =
    let before = !counted in
    let after = leg_steps leg in
    if box_at > before && box_at <= after then Some (box_at - before) else None
  in
  let call name = calls := name :: !calls in
  ({
     walk =
       (fun leg ->
         call "walk";
         to_wall leg);
     tap_ahead =
       (fun leg ->
         call "tap";
         ignore (leg_steps leg));
     leave_house =
       (fun () ->
         call "leave";
         door);
     reenter_house =
       (fun () ->
         call "back in";
         back_in);
     mount_bike =
       (fun () ->
         call "bike";
         true);
     ride =
       (fun leg ->
         call "ride";
         to_wall leg);
     log = ignore;
   }
    : R.game_steps)

type walked = {
  calls : string list;  (** Newest first. *)
  result : (R.ride_report list, string) result;
}

let walked ?door ?back_in ~box_at moves =
  let calls = ref [] in
  let result = R.walk_route (fake ?door ?back_in ~box_at calls) moves in
  { calls = !calls; result }

let only_box w =
  match w.result with Ok [ box ] -> Some box | Ok _ | Error _ -> None

let box_where w f = assert_that (only_box w) (is_some_and f)
let prep_box = lazy (walked ~box_at:250 (Lazy.force prep_route))
let prep_no_box = lazy (walked ~box_at:0 (Lazy.force prep_route))
let prep_no_door = lazy (walked ~door:false ~box_at:0 (Lazy.force prep_route))

let walk_tests =
  [
    ( "the walk makes every move" >:: fun _ ->
      assert_that
        (List.length (Lazy.force prep_box).calls)
        (int (List.length (Lazy.force prep_route))) );
    ( "a box is placed at its step" >:: fun _ ->
      box_where (Lazy.force prep_box) (fun (b : R.ride_report) ->
          assert_that (b.steps_before + b.tiles_in) (int 250)) );
    ( "a box at 250 is on the last south leg" >:: fun _ ->
      box_where (Lazy.force prep_box) (fun (b : R.ride_report) ->
          assert_that (D.name b.leg.direction) (string (D.name D.South))) );
    ( "no box, no report" >:: fun _ ->
      assert_that (Lazy.force prep_no_box).result (is_ok_and_holds (size_is 0))
    );
    ( "no door fade fails" >:: fun _ ->
      assert_that (Lazy.force prep_no_door).result is_error );
    ( "nothing is pressed after a missed door fade" >:: fun _ ->
      assert_that (List.hd (Lazy.force prep_no_door).calls) (string "leave") );
  ]

let walk d n : R.leg = { direction = d; tiles = n; to_wall = false }

(* The house route: each move, the count after it, and where it leaves the
   player. *)
let house_moves =
  let open D in
  let crossings =
    List.concat
      (List.init 12 (fun i ->
           [
             (R.Walk (leg East 10), 4 + (20 * i) + 10, (11, 7));
             (R.Walk (leg West 10), 4 + (20 * i) + 20, (1, 7));
           ]))
  in
  [ (R.Walk (leg South 3), 3, (2, 7)); (R.Walk (leg West 1), 4, (1, 7)) ]
  @ crossings
  @ [
      (R.Walk (leg North 3), 247, (1, 4));
      (R.Walk (leg South 3), 250, (1, 7));
      (R.Walk (walk East 3), 253, (4, 7));
      (R.Leave_house, 253, (12, 14));
      (R.Reenter_house, 253, (4, 7));
      (R.Tap_ahead (walk North 1), 254, (4, 6));
    ]

let move_leg = function
  | R.Walk l | R.Tap_ahead l | R.Ride l -> Some l
  | R.Leave_house | R.Reenter_house | R.Mount_bike -> None

(* Where a move leaves the player: the door warps out to (12, 14) and back
   onto the mat (4, 7). *)
let after_move at = function
  | R.Leave_house -> (12, 14)
  | R.Reenter_house -> (4, 7)
  | m -> Option.fold ~none:at ~some:(fun l -> R.ends_at at [ l ]) (move_leg m)

(* The count and tile after each of the house route's moves. *)
let house_progress =
  List.rev
    (snd
       (List.fold_left
          (fun ((n, at), acc) m ->
            let next = (n + R.steps [ m ], after_move at m) in
            (next, next :: acc))
          ((0, (2, 4)), [])
          R.house_route))

let house_move_tests =
  List.concat
    (List.mapi
       (fun i ((_, count, pos), (n, at)) ->
         let name = Printf.sprintf "house move %d" (i + 1) in
         [
           (name ^ ": the count" >:: fun _ -> assert_that n (int count));
           (name ^ ": the tile" >:: fun _ -> assert_that at (tile pos));
         ])
       (List.combine house_moves house_progress))

let house_route_tests =
  [
    ("12 house loops" >:: fun _ -> assert_that R.house_loops (int 12));
    ( "the house route's moves" >:: fun _ ->
      assert_that R.house_route
        (elements_are (List.map (fun (m, _, _) -> move_is m) house_moves)) );
    ( "the house route counts the prep's steps" >:: fun _ ->
      assert_that (R.steps R.house_route) (int R.prep_steps) );
    ( "one walk not to a wall: the taps onto the mat" >:: fun _ ->
      assert_that
        (List.filter
           (function R.Walk l -> not l.to_wall | _ -> false)
           R.house_route)
        (elements_are [ move_is (R.Walk (walk East 3)) ]) );
  ]

let house_box = lazy (walked ~box_at:100 R.house_route)
let house_no_door = lazy (walked ~door:false ~box_at:0 R.house_route)
let house_no_back_in = lazy (walked ~back_in:false ~box_at:0 R.house_route)

let house_walk_tests =
  [
    ( "a house box is placed at its step" >:: fun _ ->
      box_where (Lazy.force house_box) (fun (b : R.ride_report) ->
          assert_that (b.steps_before + b.tiles_in) (int 100)) );
    ( "a house box at 100 is on a crossing" >:: fun _ ->
      box_where (Lazy.force house_box) (fun (b : R.ride_report) ->
          assert_that b.leg.tiles (int 10)) );
    ( "the house walk makes every move" >:: fun _ ->
      assert_that
        (List.length (Lazy.force house_box).calls)
        (int (List.length R.house_route)) );
    ( "the house walk ends with the tap" >:: fun _ ->
      assert_that (List.hd (Lazy.force house_box).calls) (string "tap") );
    ( "no fade out of the house fails" >:: fun _ ->
      assert_that (Lazy.force house_no_door).result is_error );
    ( "no fade out: stops at the door" >:: fun _ ->
      assert_that (List.hd (Lazy.force house_no_door).calls) (string "leave") );
    ( "no fade back in fails" >:: fun _ ->
      assert_that (Lazy.force house_no_back_in).result is_error );
    ( "no fade back in: stops there" >:: fun _ ->
      assert_that
        (List.hd (Lazy.force house_no_back_in).calls)
        (string "back in") );
  ]

let suite =
  "daycare_step_route"
  >::: legs_tests @ route_tests @ walk_tests @ house_route_tests
       @ house_move_tests @ house_walk_tests

let () = run_test_tt_main suite
