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

let in_sight w ~beaten ~before_leg t leg =
  let stepped = if before_leg then [] else leg_tiles w leg in
  List.sort_uniq Connected_maps.compare_place (stepped @ !t)
  |> List.filter_map (seen_by w ~beaten)

let placed_line (place : Connected_maps.place) =
  Printf.sprintf
    "Route: only %s of the tiles walked is in an unbeaten trainer's sight: the \
     player stands there."
    (Grid_geometry.Tile_pos.to_string place.tile)

let reckoned_line seen =
  Printf.sprintf
    "Route: a trainer's battle mid-leg, %d tiles walked in sight; on as \
     reckoned."
    (List.length seen)

let place_by_battle ~log w ~beaten ~before_leg t leg =
  match in_sight w ~beaten ~before_leg t leg with
  | [ ((place, _) as one) ] ->
      log (placed_line place);
      Some one
  | seen ->
      log (reckoned_line seen);
      None
