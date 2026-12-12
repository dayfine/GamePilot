type start = From_vermilion | From_route1

(* pokefirered src/data/region_map/region_map_sections.json: MAPSEC_ROUTE_1 at
   x 4, y 9, 1 wide and 2 high. On a route the cursor starts on the player's
   part of it (src/region_map.c, GetPlayerPositionOnRegionMap: y / (40 / 2)
   on Route 1's 40 tiles), and the search stands near the south edge. *)
let route1_cell = { Grid_geometry.Tile_pos.x = 4; y = 10 }

let town table name =
  Option.to_result
    ~none:("no " ^ name ^ " in the fly table")
    (Fly_towns.find table name)

(* Vermilion City is one cell (MAPSEC_VERMILION_CITY, 1 by 1), its town's in
   the fly table; the ferry lands the player in it (src/seagallop.c,
   MAP_VERMILION_CITY). *)
let start_cell table = function
  | From_route1 -> Ok route1_cell
  | From_vermilion ->
      Result.map
        (fun (t : Fly_towns.town) -> t.cell)
        (town table "VermilionCity")

let plan table ~slot start =
  let ( let* ) = Result.bind in
  let* pallet = town table "PalletTown" in
  let* from_cell = start_cell table start in
  Ok { Fly.town = pallet; slot; from_cell = Some from_cell }
