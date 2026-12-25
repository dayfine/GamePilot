open Grid_maps

type t = Connected_maps.place list ref

(* Enough for the walks of a stretch between sure places, small enough that
   trainers far behind rarely make a battle's tile ambiguous. *)
let max_tiles = 48
let create () = ref []
let knows t place = t := [ place ]

let start_from t place =
  match !t with
  | p :: _ when Connected_maps.compare_place p place = 0 -> ()
  | _ -> knows t place

let rec take n = function
  | x :: rest when n > 0 -> x :: take (n - 1) rest
  | _ -> []

let leg_tiles w (leg : Connected_maps.place Grid_planning.Leg.t) =
  match leg.kind with
  | Walk { tiles; _ } ->
      List.map
        (fun (s : Connected_maps.place Grid_planning.Leg.step) -> s.next)
        (Trainer_crossing.leg_steps w leg tiles)
  | Special_step _ | Face -> []

let walked w t (leg : Connected_maps.place Grid_planning.Leg.t) =
  if leg.warps then knows t leg.finish
  else t := take max_tiles (List.rev_append (leg_tiles w leg) !t)

let seen_by w ~beaten place =
  match Trainer_sight.seeing w ~beaten place with
  | [] -> None
  | trainers -> Some (place, trainers)

let in_sight w ~beaten t leg =
  List.sort_uniq Connected_maps.compare_place (leg_tiles w leg @ !t)
  |> List.filter_map (seen_by w ~beaten)

(* The newest tile is where the leg starts, as reckoned. *)
let leg_start_in_sight w ~beaten t =
  match !t with [] -> None | start :: _ -> seen_by w ~beaten start

let placed_line (place : Connected_maps.place) =
  Printf.sprintf
    "Route: only %s of the tiles walked is in an unbeaten trainer's sight: the \
     player stands there."
    (Grid_geometry.Tile_pos.to_string place.tile)

let leg_start_line (place : Connected_maps.place) =
  Printf.sprintf
    "Route: a trainer's text before the leg's first step: the player stands on \
     %s."
    (Grid_geometry.Tile_pos.to_string place.tile)

let reckoned_line seen =
  Printf.sprintf
    "Route: a trainer's battle mid-leg, %d tiles walked in sight; on as \
     reckoned."
    (List.length seen)

let place_by_battle ~log w ~beaten ~before_leg t leg =
  let start = if before_leg then leg_start_in_sight w ~beaten t else None in
  match (start, in_sight w ~beaten t leg) with
  | (Some (place, _) as at), _ ->
      log (leg_start_line place);
      at
  | None, [ ((place, _) as one) ] ->
      log (placed_line place);
      Some one
  | None, seen ->
      log (reckoned_line seen);
      None
