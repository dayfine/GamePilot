(* The fly map's towns, as the fork's PokemonFRLG_AutoStoryFieldMoves_Tests
   test_fly_map checks them: every cell on the map, no two towns of a region
   on one cell, no two of one name; and the cursor's presses to a town. The
   Sevii regions' cells and landings are pokefirered's
   (region_map_layout_sevii_*.h, heal_locations.json). From a known start
   cell, only the taps from it. *)

open Frlg_actions

let table = Result.get_ok (Fly_towns.load ())

let cells_on_map () =
  List.filter
    (fun (t : Fly_towns.town) ->
      t.cell.x < 0 || t.cell.x >= table.columns || t.cell.y < 0
      || t.cell.y >= table.rows)
    table.towns
  |> List.map (fun (t : Fly_towns.town) -> t.name)
  |> String.concat ", "

let distinct key =
  let keys = List.map key table.towns in
  string_of_bool (List.length (List.sort_uniq compare keys) = List.length keys)

let presses ?from town =
  Fly_towns.cursor_presses ?from (Option.get (Fly_towns.find table town))
  |> List.map (function
       | Wire.Press { buttons; hold_ms; _ } ->
           String.concat "+" (List.map Wire.string_of_button buttons)
           ^ " " ^ string_of_int hold_ms
       | Wire.Wait { wait_ms } -> "wait " ^ string_of_int wait_ms)
  |> String.concat ", "

let roamer_presses start =
  match Roamer_fly.plan table ~slot:3 start with
  | Error e -> e
  | Ok plan ->
      Fly_towns.cursor_presses ?from:plan.from_cell plan.town
      |> List.length |> string_of_int

let in_region region =
  List.filter (fun (t : Fly_towns.town) -> t.region = region) table.towns
  |> List.map (fun (t : Fly_towns.town) ->
         Printf.sprintf "%s (%d, %d) -> %s" t.name t.cell.x t.cell.y
           (Pokemon_engine.Pose.observed_to_string t.landing))
  |> String.concat "; "

let same_region a b =
  let town name = Option.get (Fly_towns.find table name) in
  string_of_bool (Fly_towns.same_region (town a) (town b))

let bad json =
  match Fly_towns.parse (Yojson.Safe.from_string json) with
  | Ok _ -> "parsed"
  | Error e -> e

let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "fly_towns"
    [
      case "every town's cell is on the fly map" cells_on_map "";
      case "no two towns share a cell"
        (fun () ->
          distinct (fun (t : Fly_towns.town) -> (t.region, t.cell.x, t.cell.y)))
        "true";
      case "no two towns share a name"
        (fun () -> distinct (fun (t : Fly_towns.town) -> t.name))
        "true";
      case "to Viridian City: the corner, 4 right, 8 down"
        (fun () -> presses "ViridianCity")
        "Up+Left 3000, Right 80, Right 80, Right 80, Right 80, Down 80, Down \
         80, Down 80, Down 80, Down 80, Down 80, Down 80, Down 80";
      case "to Pallet Town from Route 1's lower cell: 1 down, no corner"
        (fun () -> presses ~from:{ x = 4; y = 10 } "PalletTown")
        "Down 80";
      case "to Pallet Town from Vermilion City: 10 left, 2 down"
        (fun () -> presses ~from:{ x = 14; y = 9 } "PalletTown")
        "Left 80, Left 80, Left 80, Left 80, Left 80, Left 80, Left 80, Left \
         80, Left 80, Left 80, Down 80, Down 80";
      case "to Cerulean City from Pallet Town: 10 right, 8 up"
        (fun () -> presses ~from:{ x = 4; y = 11 } "CeruleanCity")
        "Right 80, Right 80, Right 80, Right 80, Right 80, Right 80, Right 80, \
         Right 80, Right 80, Right 80, Up 80, Up 80, Up 80, Up 80, Up 80, Up \
         80, Up 80, Up 80";
      case "from the town's own cell: no press"
        (fun () -> presses ~from:{ x = 4; y = 8 } "ViridianCity")
        "";
      case "the roamer's Fly from Route 1: one press"
        (fun () -> roamer_presses Roamer_fly.From_route1)
        "1";
      case "the roamer's Fly from Vermilion City: twelve presses"
        (fun () -> roamer_presses Roamer_fly.From_vermilion)
        "12";
      case "Indigo Plateau lands outside"
        (fun () ->
          match Fly_towns.find table "IndigoPlateau" with
          | Some t -> Pokemon_engine.Pose.observed_to_string t.landing
          | None -> "none")
        "IndigoPlateau_Exterior (11, 7) south";
      case "Sevii 1-3: the cells and the landings below each Center"
        (fun () -> in_region "sevii_123")
        "OneIsland (1, 8) -> OneIsland (14, 6) south; TwoIsland (9, 9) -> \
         TwoIsland (21, 8) south; ThreeIsland (18, 12) -> ThreeIsland (14, 28) \
         south";
      case "Sevii 4-5"
        (fun () -> in_region "sevii_45")
        "FourIsland (3, 4) -> FourIsland (18, 21) south; FiveIsland (16, 11) \
         -> FiveIsland (18, 7) south";
      case "Sevii 6-7"
        (fun () -> in_region "sevii_67")
        "SixIsland (17, 5) -> SixIsland (11, 12) south; SevenIsland (5, 8) -> \
         SevenIsland (12, 4) south";
      case "to One Island: the corner, 1 right, 8 down"
        (fun () -> presses "OneIsland")
        "Up+Left 3000, Right 80, Down 80, Down 80, Down 80, Down 80, Down 80, \
         Down 80, Down 80, Down 80";
      case "One Island and Three Island: one region"
        (fun () -> same_region "OneIsland" "ThreeIsland")
        "true";
      case "One Island and Four Island: two regions"
        (fun () -> same_region "OneIsland" "FourIsland")
        "false";
      case "Vermilion and One Island: two regions"
        (fun () -> same_region "VermilionCity" "OneIsland")
        "false";
      case "a region with no name"
        (fun () ->
          bad {|{"columns": 22, "rows": 15, "regions": [{"towns": []}]}|})
        "fly_towns.json: regions[0].name is missing.";
      case "a cell that is not [x, y]"
        (fun () ->
          bad
            {|{"columns": 22, "rows": 15, "regions": [{"name": "kanto", "towns": [{"name": "A", "cell": [1], "landing": {"map": "A", "tile": [0, 0]}}]}]}|})
        "fly_towns.json: regions[0].towns[0].cell is not [x, y].";
    ]
