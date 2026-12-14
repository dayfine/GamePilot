(* The Day Care egg's step route: leg ends on pokefirered's Four Island tiles,
   step totals, and the walk over fake game steps. *)

open Frlg_actions
module R = Daycare_step_route

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let door = (12, 14)
let lap_start = (18, 14)
let total legs = List.fold_left (fun n (l : R.leg) -> n + l.tiles) 0 legs

(* Each leg's end, as the user's route draws it. *)
let ends start legs =
  List.rev
    (snd
       (List.fold_left
          (fun (at, acc) leg ->
            let next = R.ends_at at [ leg ] in
            (next, next :: acc))
          (start, []) legs))

let test_legs () =
  check "house" (R.house_steps = 5);
  check "door leg" (R.ends_at door [ R.door_leg ] = lap_start);
  check "lap" (total R.lap = 60);
  check "filler" (total R.filler = 44);
  check "lap comes back" (R.ends_at lap_start R.lap = lap_start);
  check "lap corners"
    (ends lap_start R.lap
    = [
        (18, 16);
        (28, 16);
        (28, 23);
        (30, 23);
        (30, 22);
        (9, 22);
        (9, 14);
        (18, 14);
      ]);
  check "filler comes back" (R.ends_at (9, 22) R.filler = (9, 22));
  check "all outside legs to a wall"
    (List.for_all (fun (l : R.leg) -> l.to_wall) (R.lap @ R.filler))

let ride_legs moves =
  List.filter_map (function R.Ride l -> Some l | _ -> None) moves

let leg d n : R.leg = { direction = d; tiles = n; to_wall = true }

(* The user's 01 route after the house, leg by leg. *)
let user_prep =
  let open Grid_geometry.Direction in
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

let test_route () =
  match R.route ~steps:R.prep_steps with
  | Error e -> check e false
  | Ok moves ->
      check "254" (R.steps moves = 254);
      let rides = ride_legs moves in
      check "the user's legs" (rides = user_prep);
      check "ends at (28, 23)" (R.ends_at door rides = (28, 23));
      check "roll leg right to the mailbox"
        (R.ends_at (28, 23) [ R.roll_leg ] = (30, 23));
      check "house first, then the bike"
        (match moves with
        | R.Walk _ :: R.Walk _ :: R.Leave_house :: R.Mount_bike :: _ -> true
        | _ -> false);
      check "a count no leg ends on refused"
        (Result.is_error (R.route ~steps:12));
      check "below the house refused" (Result.is_error (R.route ~steps:3));
      (match R.route_on ~steps:2575 with
      | Ok on ->
          check "ride on: 2321" (R.steps on = 2575 - 254);
          check "ride on from (28, 23) to the lap's start"
            (R.ends_at (28, 23) (ride_legs on) = lap_start);
          check "first leg east" ((List.hd (ride_legs on)).direction = East)
      | Error e -> check e false);
      check "not past the prep refused"
        (Result.is_error (R.route_on ~steps:254))

(* A fake: rides counted, and a box on the ride where step [box_at] falls. *)
let fake ?(door = true) ~box_at calls =
  let counted = ref 0 in
  let leg_steps (leg : R.leg) =
    counted := !counted + leg.tiles;
    !counted
  in
  ({
     walk =
       (fun leg ->
         calls := "walk" :: !calls;
         ignore (leg_steps leg));
     leave_house =
       (fun () ->
         calls := "leave" :: !calls;
         door);
     mount_bike =
       (fun () ->
         calls := "bike" :: !calls;
         true);
     ride =
       (fun leg ->
         calls := "ride" :: !calls;
         let before = !counted in
         let after = leg_steps leg in
         if box_at > before && box_at <= after then Some (box_at - before)
         else None);
     log = ignore;
   }
    : R.game_steps)

let test_walk () =
  let moves = Result.get_ok (R.route ~steps:R.prep_steps) in
  let calls = ref [] in
  let box = R.walk_route (fake ~box_at:250 calls) moves in
  check "every move" (List.length !calls = List.length moves);
  (match box with
  | Ok [ { steps_before; leg; tiles_in } ] ->
      check "box before its leg" (steps_before + tiles_in = 250);
      check "box on the last lap's south leg" (leg.direction = South)
  | _ -> check "box seen" false);
  check "no box" (R.walk_route (fake ~box_at:0 (ref [])) moves = Ok []);
  let calls = ref [] in
  check "no door fade fails"
    (Result.is_error (R.walk_route (fake ~door:false ~box_at:0 calls) moves));
  check "nothing after the door" (List.hd !calls = "leave")

let () =
  test_legs ();
  test_route ();
  test_walk ();
  print_endline "daycare_step_route: ok"
