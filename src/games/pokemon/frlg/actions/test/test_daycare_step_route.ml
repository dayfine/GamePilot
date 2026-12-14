(* The Day Care egg's step route: leg ends on pokefirered's Four Island tiles,
   step totals, and the walk over fake game steps. *)

open Frlg_actions
module R = Daycare_step_route

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let door = (12, 14)
let corner = (9, 14)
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
  check "door legs" (total R.door_legs = 53);
  check "lap" (total R.lap = 56);
  check "door legs end at the corner" (R.ends_at door R.door_legs = corner);
  check "lap comes back" (R.ends_at corner R.lap = corner);
  check "lap corners"
    (ends corner R.lap
    = [
        (18, 14);
        (18, 16);
        (28, 16);
        (28, 23);
        (17, 23);
        (17, 21);
        (9, 21);
        (9, 14);
      ]);
  check "all outside legs to a wall"
    (List.for_all (fun (l : R.leg) -> l.to_wall) (R.door_legs @ R.lap))

let ride_legs moves =
  List.filter_map (function R.Ride l -> Some l | _ -> None) moves

let test_route () =
  match R.route ~steps:R.prep_steps with
  | Error e -> check e false
  | Ok moves ->
      check "254" (R.steps moves = 254);
      let rides = ride_legs moves in
      check "ends at (28, 23)" (R.ends_at door rides = (28, 23));
      check "roll leg to the Center's wall"
        (R.ends_at (28, 23) [ R.roll_leg ] = (17, 23));
      check "last leg south"
        ((List.nth rides (List.length rides - 1)).direction = South);
      check "house first, then the bike"
        (match moves with
        | R.Walk _ :: R.Walk _ :: R.Leave_house :: R.Mount_bike :: _ -> true
        | _ -> false);
      check "mid-leg count refused" (Result.is_error (R.route ~steps:256));
      check "below the house refused" (Result.is_error (R.route ~steps:3));
      let laps = R.route ~steps:(5 + 53 + (45 * 56)) in
      (match R.route_on ~from:R.prep_steps ~steps:2578 with
      | Ok on ->
          check "ride on: 2324" (R.steps on = 2578 - 254);
          check "ride on from (28, 23) to the corner"
            (R.ends_at (28, 23) (ride_legs on) = corner);
          check "first leg west" ((List.hd (ride_legs on)).direction = West)
      | Error e -> check e false);
      check "45 laps back at the corner"
        (match laps with
        | Ok m -> R.ends_at door (ride_legs m) = corner
        | Error _ -> false)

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
