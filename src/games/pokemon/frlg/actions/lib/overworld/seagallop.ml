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
let vermilion_city = { name = vermilion; harbor = vermilion }
let four_island = { name = "FourIsland"; harbor = "FourIsland_Harbor" }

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

(* With the Rainbow Pass a Sevii sailor shows the destination pages instead
   (EventScript_SeviiDestinationsPage1, DrawSeagallopDestinationMenu): page 0
   lists VERMILION and ONE to FOUR ISLAND, less the harbor sailed from, four
   of them, then OTHER and EXIT. It is read before the list without the Rainbow
   Pass, whose window it covers. *)
let first_page_rows = 4

let first_page_places =
  [ vermilion_city; one_island; two_island; three_island; four_island ]

let first_page from =
  List.filteri
    (fun i _ -> i < first_page_rows)
    (List.filter (fun (i : island) -> i.harbor <> from) first_page_places)

(* Vermilion's sailor shows the pages only after its SEVII ISLANDS row, which
   is not read. *)
let first_page_choice from to_name =
  if from = vermilion then None
  else
    Option.map
      (fun row ->
        ( List.nth (first_page from) row,
          { list = Script_menu.seagallop_destinations; row } ))
      (List.find_index (fun (i : island) -> i.name = to_name) (first_page from))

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

let list_choice from to_name list =
  Option.map
    (fun row -> (List.nth list row, { list = island_list from; row }))
    (List.find_index (fun (i : island) -> i.name = to_name) list)

(* The Rainbow Pass's page first, then the list without it. *)
let island_trip from to_name list =
  match
    List.filter_map Fun.id
      [ first_page_choice from to_name; list_choice from to_name list ]
  with
  | (to_, _) :: _ as found -> Ok { from; to_; choices = List.map snd found }
  | [] -> bad (Printf.sprintf "%s%s's list has no %s" where from to_name)

(* Navel Rock's and Birth Island's sailors sail only back to Vermilion
   (MULTICHOICE_SEAGALLOP_VERMILION: VERMILION, EXIT). *)
let return_trip from to_name =
  if to_name = vermilion then
    Ok
      {
        from;
        to_ = vermilion_city;
        choices = [ { list = Script_menu.seagallop_return; row = 0 } ];
      }
  else bad (Printf.sprintf "%s%s's list has no %s" where from to_name)

let ticket_harbors = [ navel_rock.harbor; birth_island.harbor ]

let trip_on from to_name =
  match (List.assoc_opt from islands, ticket_trip from to_name) with
  | _, _ when List.mem from ticket_harbors -> return_trip from to_name
  | _, Some trip when from = vermilion -> Ok trip
  | None, _ -> bad (where ^ "no Seagallop list is read at " ^ from)
  | Some list, _ -> island_trip from to_name list

let trip_of_args ~from args =
  match (from, Json_field.string ~where "to" args) with
  | _, Error e -> bad e
  | None, _ -> bad (where ^ "no harbor to sail from: the position is unknown")
  | Some from, Ok to_ -> trip_on from to_

(* sSeagallopSpawnLocations: (8, 5) of every Sevii harbor, Navel Rock's and
   Birth Island's; (23, 32) on Vermilion's pier, which a warp with no warp id
   leaves facing as the player faced on board, not known here. *)
let landing : Grid_geometry.Tile_pos.t = { x = 8; y = 5 }
let vermilion_landing : Grid_geometry.Tile_pos.t = { x = 23; y = 32 }

let arrival trip : Pokemon_engine.Pose.observed =
  if trip.to_.harbor = vermilion then
    { at_map = vermilion; at_tile = vermilion_landing; faces = None }
  else { at_map = trip.to_.harbor; at_tile = landing; faces = Some South }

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

(* A box held still this long with neither list nor arrow is a script's
   button wait (pret's msgbox), a page all the same. *)
let arrowless_page_ms = 2000

(* Neither list nor arrow in time: a box still up is an arrowless page, else
   the list is still coming. *)
let after_still_box trip ready =
  match Effects.read () with
  | Some m when Dialog.dialog_up m -> None
  | _ ->
      shown_choice trip
        (M.await_screen ~timeout_ms:list_timeout_ms ~code:"no_seagallop_list"
           "the sailor's list" ready)

let list_or_page trip =
  let ready m = shown_choice trip m <> None || Dialog.advance_arrow m in
  match Effects.await ~timeout_ms:arrowless_page_ms ready with
  | Holds m -> shown_choice trip m
  | Timeout -> after_still_box trip ready

(* Pages before the list: Vermilion's "Ah, you have a TRI-PASS."
   (VermilionCity_Text_BoardSeagallopTriPass), and a ticket's first showing
   (VermilionCity_EventScript_ShowMysticTicket), whose last page ("We'll be
   happy to take you to NAVEL ROCK anytime.") waits with no arrow; A turns
   each. The Sevii sailors ask at once. *)
let rec open_list trip pages =
  match list_or_page trip with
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
