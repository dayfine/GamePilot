open Grid_maps
open Grid_geometry

let ( let* ) = Result.bind

let place_text (p : Connected_maps.place) =
  Printf.sprintf "(%d, %d)" p.tile.x p.tile.y

let no_step direction from =
  Error
    (Printf.sprintf "no step %s from %s" (Direction.name direction)
       (place_text from))

(* [tiles] presses toward [direction] from [from]: each press and what it did,
   last first, and where the last left the player. *)
let rec presses (model : _ Grid_planning.Step_model.t) from direction tiles acc
    =
  if tiles = 0 then Ok (acc, from)
  else
    match model.press from direction with
    | None -> no_step direction from
    | Some (s : Connected_maps.place Grid_planning.Leg.step) ->
        presses model s.next direction (tiles - 1) ((direction, s) :: acc)

let leg_legs (model : _ Grid_planning.Step_model.t) from
    ({ direction; tiles } : Pokemon_engine.Pokemon_action.leg) =
  if tiles < 1 then
    Error
      (Printf.sprintf "a leg %s of %d tiles" (Direction.name direction) tiles)
  else
    let* steps, at = presses model from direction tiles [] in
    Ok (Grid_planning.Leg.join ~held_at:model.held_at from (List.rev steps), at)

let plan model ~from legs =
  let rec go at acc = function
    | [] -> Ok (List.concat (List.rev acc))
    | leg :: rest ->
        let* walk, at = leg_legs model at leg in
        go at (walk :: acc) rest
  in
  go from [] legs
