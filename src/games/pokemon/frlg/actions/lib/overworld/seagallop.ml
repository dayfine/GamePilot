open Frlg_readers
module M = Menu_input
module Steps = Frlg_menu_cursor.Cursor_steps

type island = { name : string; harbor : string }
type choice = { list : Script_menu.t; row : int }
type trip = { from : string; to_ : island; choices : choice list }

let one_island = { name = "OneIsland"; harbor = "OneIsland_Harbor" }
let two_island = { name = "TwoIsland"; harbor = "TwoIsland_Harbor" }
let three_island = { name = "ThreeIsland"; harbor = "ThreeIsland_Harbor" }
let navel_rock = { name = "NavelRock"; harbor = "NavelRock_Harbor" }
let birth_island = { name = "BirthIsland"; harbor = "BirthIsland_Harbor" }
let vermilion = "VermilionCity"

let islands =
  [
    (one_island.harbor, [ two_island; three_island ]);
    (two_island.harbor, [ one_island; three_island ]);
    (vermilion, [ one_island; two_island; three_island ]);
  ]

(* With the Rainbow Pass, a ticket puts its island on Vermilion's list
   (VermilionCity_EventScript_ChooseSeagallopDestRainbowPass): the list with
   both tickets is read before the one with the AuroraTicket only, whose
   window it covers. *)
let ticket_islands =
  [
    ( navel_rock,
      [
        { list = Script_menu.seagallop_navel_birth; row = 1 };
        { list = Script_menu.seagallop_navel; row = 1 };
      ] );
    ( birth_island,
      [
        { list = Script_menu.seagallop_navel_birth; row = 2 };
        { list = Script_menu.seagallop_birth; row = 1 };
      ] );
  ]

let island_list from =
  if from = vermilion then Script_menu.seagallop_vermilion
  else Script_menu.seagallop_islands

let where = "ferry: "
let bad e = Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" e)

let ticket_trip from to_name =
  List.find_map
    (fun ((island : island), choices) ->
      if island.name = to_name then Some { from; to_ = island; choices }
      else None)
    ticket_islands

let on_list from list row =
  {
    from;
    to_ = List.nth list row;
    choices = [ { list = island_list from; row } ];
  }

let island_trip from to_name list =
  match List.find_index (fun (i : island) -> i.name = to_name) list with
  | Some row -> Ok (on_list from list row)
  | None -> bad (Printf.sprintf "%s%s's list has no %s" where from to_name)

let trip_on from to_name =
  match (List.assoc_opt from islands, ticket_trip from to_name) with
  | _, Some trip when from = vermilion -> Ok trip
  | None, _ -> bad (where ^ "no Seagallop list is read at " ^ from)
  | Some list, _ -> island_trip from to_name list

let trip_of_args ~from args =
  match (from, Json_field.string ~where "to" args) with
  | _, Error e -> bad e
  | None, _ -> bad (where ^ "no harbor to sail from: the position is unknown")
  | Some from, Ok to_ -> trip_on from to_

(* sSeagallopSpawnLocations: (8, 5) of every Sevii harbor, Navel Rock's and
   Birth Island's. *)
let landing : Grid_geometry.Tile_pos.t = { x = 8; y = 5 }

let arrival trip : Pokemon_engine.Pose.observed =
  { at_map = trip.to_.harbor; at_tile = landing; faces = Some South }

(* The text box opening after the A, as a talk's. *)
let talk_ms = 500

(* The sailor's "Where do you want to sail?" prints before the list shows. *)
let list_timeout_ms = 5000

(* Between the A presses on the island while the list does not close. *)
let pick_press_ms = 1000
let max_pick_presses = 3

(* Every list's probes once: each brings the text box's. *)
let probes trip =
  List.concat_map (fun c -> Script_menu.probes c.list) trip.choices
  |> List.sort_uniq (fun (a : Wire.probe_spec) b -> compare a.id b.id)

let shown_choice trip m =
  List.find_opt (fun c -> Script_menu.cursor_row c.list m <> None) trip.choices

let list_closed c m = Script_menu.cursor_row c.list m = None

let pick c =
  match
    Steps.step_to ~timeout_ms:list_timeout_ms
      ~tap:(fun b -> M.taps b 1)
      (Script_menu.cursor_row c.list)
      c.row
  with
  | Reached ->
      M.press_until ~max_presses:max_pick_presses ~code:"seagallop_list_open"
        "the Seagallop list closed" Wire.A ~cooldown_ms:pick_press_ms
        (list_closed c)
  | Unread -> M.fail "no_seagallop_list" "the sailor's list did not show"
  | Stuck at ->
      M.fail "no_seagallop_list"
        (Printf.sprintf "the list's cursor stayed on %d, not %d" at c.row)

(* Pages before the list: Vermilion's "Ah, you have a TRI-PASS."
   (VermilionCity_Text_BoardSeagallopTriPass), and a ticket's first showing
   (VermilionCity_EventScript_ShowMysticTicket); each ends on its advance
   arrow, and A turns it. The Sevii sailors ask at once. *)
let rec open_list trip pages =
  let m =
    M.await_screen ~timeout_ms:list_timeout_ms ~code:"no_seagallop_list"
      "the sailor's list" (fun m ->
        shown_choice trip m <> None || Dialog.advance_arrow m)
  in
  match shown_choice trip m with
  | Some c -> c
  | None when pages < M.max_pages ->
      M.press Wire.A ~cooldown_ms:M.page_press_ms;
      open_list trip (pages + 1)
  | None -> M.fail "no_seagallop_list" "the sailor's list did not show"

let sail ~log trip =
  log (Printf.sprintf "Seagallop: %s to %s." trip.from trip.to_.name);
  M.press Wire.A ~cooldown_ms:talk_ms;
  Effects.with_probes (probes trip) (fun () ->
      let c = open_list trip 0 in
      log (Printf.sprintf "Seagallop: the list's row %d." c.row);
      pick c);
  M.raise_error
    (Scene_readings.settle ~await_fade_in:true Talk ~label:"Seagallop"
       ~battle_ends:false ~log)

let run ~log ~from args =
  Result.bind (trip_of_args ~from args) (fun trip ->
      Result.map (fun () -> arrival trip) (M.run (fun () -> sail ~log trip)))
