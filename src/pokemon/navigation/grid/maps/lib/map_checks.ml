open Json_field
open Map_features
open Map_gates

let inside (map : Map_data.t) what pos =
  if not (Grid.contains map.tiles pos) then
    error "%s %s is outside the %dx%d map." what (Tile_pos.to_string pos)
      (Grid.width map.tiles) (Grid.height map.tiles)
  else Ok ()

let box_inside map what box =
  let* () = inside map what box.top_left in
  inside map what box.bottom_right

let each where key items check =
  let+ _ =
    mapi_list
      (fun i item -> check (Printf.sprintf "%s%s[%d]" where key i) item)
      items
  in
  ()

let named_places_inside ~where (map : Map_data.t) =
  let* () =
    iter_list
      (fun (name, pos) ->
        inside map (Printf.sprintf "%spoints.%s" where name) pos)
      (Map_data.String_map.bindings map.points)
  in
  iter_list
    (fun (name, tiles) -> each where ("regions." ^ name) tiles (inside map))
    (Map_data.String_map.bindings map.regions)

let object_inside map what obj =
  let* () = inside map what obj.object_pos in
  match obj.wander with
  | Some wander -> box_inside map (what ^ ".wander") wander
  | None -> Ok ()

let places_inside ~where (map : Map_data.t) =
  let* () = named_places_inside ~where map in
  let* () =
    each where "warps" map.warps (fun what warp ->
        inside map what warp.warp_pos)
  in
  let* () = each where "objects" map.objects (object_inside map) in
  let* () =
    each where "triggers" map.triggers (fun what trigger ->
        box_inside map (what ^ ".box") trigger.box)
  in
  each where "patches" map.patches (fun what patch ->
      inside map what patch.patch_pos)

let tile_is (map : Map_data.t) what pos kind name =
  let* () = inside map what pos in
  if Grid.get map.tiles pos <> kind then
    error "%s %s is not a %s tile." what (Tile_pos.to_string pos) name
  else Ok ()

(* Each gate tile is a G tile and in this gate only; returns the tiles seen. *)
let gate_tiles ~where map seen (gate : gate) =
  let what i = Printf.sprintf "%sgates.%s.tiles[%d]" where gate.gate_id i in
  let claim (i, seen) pos =
    let* () = tile_is map (what i) pos Tile_kind.Gate "G" in
    if List.exists (Tile_pos.equal pos) seen then
      error "%s %s is in another gate too." (what i) (Tile_pos.to_string pos)
    else Ok (i + 1, pos :: seen)
  in
  let rec claim_all state = function
    | [] -> Ok (snd state)
    | pos :: rest ->
        let* state = claim state pos in
        claim_all state rest
  in
  claim_all (0, seen) gate.gate_tiles

let rec all_gate_tiles ~where map seen = function
  | [] -> Ok seen
  | gate :: rest ->
      let* seen = gate_tiles ~where map seen gate in
      all_gate_tiles ~where map seen rest

let gate_switch_listed ~where (map : Map_data.t) (gate : gate) =
  match gate.control with
  | Switch { switch_id; _ }
    when not (Map_data.String_map.mem switch_id map.switches) ->
      error "%sgates.%s.switch \"%s\" is not in switches." where gate.gate_id
        switch_id
  | _ -> Ok ()

let unlisted_gate_tile (map : Map_data.t) claimed pos =
  Grid.get map.tiles pos = Tile_kind.Gate
  && not (List.exists (Tile_pos.equal pos) claimed)

let every_gate_tile_listed ~where (map : Map_data.t) claimed =
  match
    List.find_opt (unlisted_gate_tile map claimed) (Grid.positions map.tiles)
  with
  | Some pos ->
      error "%stiles has a G at %s that no gate lists." where
        (Tile_pos.to_string pos)
  | None -> Ok ()

let statue_fits map what statue =
  let* () = inside map what statue.statue_tile in
  let* () = inside map what statue.face_from in
  if
    not
      (Tile_pos.equal
         (Tile_pos.next statue.face_from statue.facing)
         statue.statue_tile)
  then
    error "%s: %s does not face %s %s." what
      (Tile_pos.to_string statue.face_from)
      (Tile_pos.to_string statue.statue_tile)
      (Direction.name statue.facing)
  else Ok ()

let button_fits map what pos =
  tile_is map what pos Tile_kind.Strength_button "Strength button (B)"

let press_fits ~where map = function
  | Statues statues -> each where "statues" statues (statue_fits map)
  | Boulder_buttons { buttons; _ } ->
      each where "buttons" buttons (button_fits map)

let switch_fits ~where (map : Map_data.t) (switch : switch) =
  let where = Printf.sprintf "%sswitches.%s." where switch.switch_name in
  if not (List.mem map.name switch.floors) then
    error "%sfloors does not name this map, %s." where map.name
  else press_fits ~where map switch.press

let hole_one_way (map : Map_data.t) what warp =
  let on_hole = Grid.get map.tiles warp.warp_pos = Tile_kind.Fall_hole in
  if on_hole && not warp.one_way then
    error "%s %s is on a hole (H) but not one_way." what
      (Tile_pos.to_string warp.warp_pos)
  else Ok ()

let holes_one_way ~where (map : Map_data.t) =
  each where "warps" map.warps (hole_one_way map)

let gates_fit ~where (map : Map_data.t) =
  let gates = List.map snd (Map_data.String_map.bindings map.gates) in
  let* claimed = all_gate_tiles ~where map [] gates in
  let* () = iter_list (gate_switch_listed ~where map) gates in
  let* () = every_gate_tile_listed ~where map claimed in
  let* () =
    iter_list
      (fun (_, switch) -> switch_fits ~where map switch)
      (Map_data.String_map.bindings map.switches)
  in
  holes_one_way ~where map
