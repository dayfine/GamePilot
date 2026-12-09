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
let rec presses w from direction tiles acc =
  if tiles = 0 then Ok (acc, from)
  else
    match Frlg_steps.press w from direction with
    | None -> no_step direction from
    | Some (s : Connected_maps.place Grid_planning.Leg.step) ->
        presses w s.next direction (tiles - 1) ((direction, s) :: acc)

let leg_legs w from ({ direction; tiles } : Pokemon_engine.Pokemon_action.leg) =
  if tiles < 1 then
    Error
      (Printf.sprintf "a leg %s of %d tiles" (Direction.name direction) tiles)
  else
    let* steps, at = presses w from direction tiles [] in
    let held_at = Frlg_steps.held_at w in
    Ok (Grid_planning.Leg.join ~held_at from (List.rev steps), at)

let plan w ~from legs =
  let rec go at acc = function
    | [] -> Ok (List.concat (List.rev acc))
    | leg :: rest ->
        let* walk, at = leg_legs w at leg in
        go at (walk :: acc) rest
  in
  go from [] legs
