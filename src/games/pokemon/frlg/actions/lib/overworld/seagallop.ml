open Frlg_readers
module M = Menu_input
module Steps = Frlg_menu_cursor.Cursor_steps

type island = { name : string; harbor : string }
type choice = { list : Script_menu.t; row : int; next : choice option }
type trip = { from : string; to_ : island; choices : choice list }

let sevii n = { name = n ^ "Island"; harbor = n ^ "Island_Harbor" }
let one_island = sevii "One"
let two_island = sevii "Two"
let three_island = sevii "Three"
let navel_rock = { name = "NavelRock"; harbor = "NavelRock_Harbor" }
let birth_island = { name = "BirthIsland"; harbor = "BirthIsland_Harbor" }
let vermilion = "VermilionCity"
let vermilion_city = { name = vermilion; harbor = vermilion }
let only list row = { list; row; next = None }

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
        only Script_menu.seagallop_navel_birth 1;
        only Script_menu.seagallop_navel 1;
      ] );
    ( birth_island,
      [
        only Script_menu.seagallop_navel_birth 2;
        only Script_menu.seagallop_birth 1;
      ] );
  ]

(* SEAGALLOP_VERMILION_CITY to SEAGALLOP_SEVEN_ISLAND, in their order
   (pokefirered include/constants/seagallop.h). *)
let rainbow_places =
  vermilion_city
  :: List.map sevii [ "One"; "Two"; "Three"; "Four"; "Five"; "Six"; "Seven" ]

let five_island_index = 5

(* With the Rainbow Pass every sailor of Vermilion and the Sevii Islands shows
   the destination pages (EventScript_SeviiDestinationsPage1 and Page2,
   DrawSeagallopDestinationMenu in src/script_menu.c), each place in the order
   above less the harbor sailed from, then OTHER and EXIT. Page 0: the first
   four from VERMILION. Page 1: three from FIVE ISLAND, or from FOUR ISLAND
   when sailing from Five Island or past. OTHER on page 0 opens page 1. *)
let first_page_rows = 4
let second_page_rows = 3

let page ~start ~rows from =
  List.filteri (fun i _ -> i >= start) rainbow_places
  |> List.filter (fun (i : island) -> i.harbor <> from)
  |> List.filteri (fun i _ -> i < rows)

let second_page_start from =
  match
    List.find_index (fun (i : island) -> i.harbor = from) rainbow_places
  with
  | Some i when i >= five_island_index -> five_island_index - 1
  | _ -> five_island_index

let row_on pages to_name =
  List.find_index (fun (i : island) -> i.name = to_name) pages

(* The island's row on page 0, else OTHER and its row on page 1. *)
let page_choice from to_name =
  let first = page ~start:0 ~rows:first_page_rows from in
  let second =
    page ~start:(second_page_start from) ~rows:second_page_rows from
  in
  match (row_on first to_name, row_on second to_name) with
  | Some row, _ -> Some (only Script_menu.seagallop_destinations row)
  | None, Some row ->
      Some
        {
          list = Script_menu.seagallop_destinations;
          row = first_page_rows;
          next = Some (only Script_menu.seagallop_more_destinations row);
        }
  | None, None -> None

(* Vermilion's sailor with a ticket shows its list first: SEVII ISLANDS, its
   top row, opens the pages (VermilionCity_EventScript_HasMysticTicket and the
   two after it). *)
let through_ticket_lists from c =
  if from <> vermilion then []
  else
    List.map
      (fun list -> { list; row = 0; next = Some c })
      [
        Script_menu.seagallop_navel_birth;
        Script_menu.seagallop_navel;
        Script_menu.seagallop_birth;
      ]

(* The pages are read first: the other lists' windows sit inside page 0's,
   so their readers may hold on it. *)
let rainbow_choices from to_name =
  match page_choice from to_name with
  | Some c -> c :: through_ticket_lists from c
  | None -> []

let where = "ferry: "
let bad e = Error (Pokemon_engine.Failure.cause ~repeats:true "bad_args" e)

let ticket_trip from to_name =
  List.find_map
    (fun ((island : island), choices) ->
      if island.name = to_name then Some { from; to_ = island; choices }
      else None)
    ticket_islands

(* Without the Rainbow Pass: Vermilion's three islands. One and Two Island's
   harbors list VERMILION above their two once Bill has said goodbye on
   Cinnabar (VAR_MAP_SCENE_CINNABAR_ISLAND 4,
   EventScript_ChooseDestFromTwoIslandVermilionAllowed and its like), the two
   alone before. The list with VERMILION is in the window of Vermilion's own,
   which holds the shorter one's, so it is read first. Three Island's lists are
   in narrower windows (no THREE ISLAND to hold), which no reader reads. *)
let list_choices from to_name =
  let two = Option.value ~default:[] (List.assoc_opt from islands) in
  let on list places = Option.map (only list) (row_on places to_name) in
  if from = vermilion then
    Option.to_list (on Script_menu.seagallop_vermilion two)
  else if two = [] then []
  else
    List.filter_map Fun.id
      [
        on Script_menu.seagallop_vermilion (vermilion_city :: two);
        on Script_menu.seagallop_islands two;
      ]

let no_island from to_name =
  bad (Printf.sprintf "%s%s's list has no %s" where from to_name)

(* The Rainbow Pass's pages first, then the lists without it. *)
let island_trip from to_name =
  let choices = rainbow_choices from to_name @ list_choices from to_name in
  match List.find_opt (fun (i : island) -> i.name = to_name) rainbow_places with
  | Some to_ when choices <> [] -> Ok { from; to_; choices }
  | _ -> no_island from to_name

(* Navel Rock's and Birth Island's sailors sail only back to Vermilion
   (MULTICHOICE_SEAGALLOP_VERMILION: VERMILION, EXIT). *)
let return_trip from to_name =
  if to_name = vermilion then
    Ok
      {
        from;
        to_ = vermilion_city;
        choices = [ only Script_menu.seagallop_return 0 ];
      }
  else no_island from to_name

let ticket_harbors = [ navel_rock.harbor; birth_island.harbor ]

let rainbow_harbor from =
  List.exists (fun (i : island) -> i.harbor = from) rainbow_places

let trip_on from to_name =
  match ticket_trip from to_name with
  | _ when List.mem from ticket_harbors -> return_trip from to_name
  | Some trip when from = vermilion -> Ok trip
  | _ when not (rainbow_harbor from) ->
      bad (where ^ "no Seagallop list is read at " ^ from)
  | _ -> island_trip from to_name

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
let rec lists c = c.list :: Option.fold ~none:[] ~some:lists c.next

(* Every list's probes once: each brings the text box's. *)
let probes trip =
  List.concat_map lists trip.choices
  |> List.concat_map Script_menu.probes
  |> List.sort_uniq (fun (a : Wire.probe_spec) b -> compare a.id b.id)

let shown_choice trip m =
  List.find_opt (fun c -> Script_menu.cursor_row c.list m <> None) trip.choices

let list_closed c m = Script_menu.cursor_row c.list m = None

(* A list whose row opens another (OTHER, SEVII ISLANDS) is left once its
   arrow is off that row: the next window may read as this one shifted, never
   on that row (its arrow starts at the top). *)
let left c m = Script_menu.cursor_row c.list m <> Some c.row

let pick_press c ~until =
  M.press_until ~max_presses:max_pick_presses ~code:"seagallop_list_open"
    "the Seagallop list closed" Wire.A ~cooldown_ms:pick_press_ms (until c)

(* The cursor moved to the row and A pressed; a row that opens another list
   is followed there, read only once the list before is left. *)
let rec pick ~log ?(after = fun _ -> true) c =
  let read m = if after m then Script_menu.cursor_row c.list m else None in
  log (Printf.sprintf "Seagallop: the list's row %d." c.row);
  match
    Steps.step_to ~timeout_ms:list_timeout_ms
      ~tap:(fun b -> M.taps b 1)
      read c.row
  with
  | Reached -> (
      match c.next with
      | None -> pick_press c ~until:list_closed
      | Some next ->
          pick_press c ~until:left;
          pick ~log ~after:(left c) next)
  | Unread -> M.fail "no_seagallop_list" "the sailor's list did not show"
  | Stuck at ->
      M.fail "no_seagallop_list"
        (Printf.sprintf "the list's cursor stayed on %d, not %d" at c.row)

(* A box held still this long with neither list nor arrow is a script's
   button wait (pret's msgbox), a page all the same. *)
let arrowless_page_ms = 2000

let await_list trip ready =
  M.await_screen ~timeout_ms:list_timeout_ms ~code:"no_seagallop_list"
    "the sailor's list" ready
  |> shown_choice trip

(* Neither in time: a box still up is an arrowless page, else a late list. *)
let after_still_box trip ready =
  match Effects.read () with
  | Some m when Dialog.dialog_up m -> None
  | _ -> await_list trip ready

let list_or_page trip =
  let ready m = shown_choice trip m <> None || Dialog.advance_arrow m in
  match Effects.await ~timeout_ms:arrowless_page_ms ready with
  | Holds m -> shown_choice trip m
  | Timeout -> after_still_box trip ready

(* Pages before the list: Vermilion's "Ah, you have a TRI-PASS."
   (VermilionCity_Text_BoardSeagallopTriPass), and a ticket's first showing
   (VermilionCity_EventScript_ShowMysticTicket), whose last page ("We'll be
   happy to take you to NAVEL ROCK anytime.") has no arrow; A turns each. *)
let rec turn_pages trip pages =
  match list_or_page trip with
  | None when pages < M.max_pages ->
      M.press Wire.A ~cooldown_ms:M.page_press_ms;
      turn_pages trip (pages + 1)
  | shown -> shown

(* The Sevii sailors ask at once: an A there may pick from an unread list. *)
let open_list trip =
  let shown =
    if trip.from = vermilion then turn_pages trip 0
    else await_list trip (fun m -> shown_choice trip m <> None)
  in
  match shown with
  | Some c -> c
  | None -> M.fail "no_seagallop_list" "the sailor's list did not show"

let sail ~log trip =
  log (Printf.sprintf "Seagallop: %s to %s." trip.from trip.to_.name);
  M.press Wire.A ~cooldown_ms:talk_ms;
  Effects.with_probes (probes trip) (fun () -> pick ~log (open_list trip));
  M.raise_error
    (Scene_readings.settle ~await_fade_in:true Talk ~label:"Seagallop"
       ~battle_ends:false ~log)

let run ~log ~from args =
  Result.bind (trip_of_args ~from args) (fun trip ->
      Result.map (fun () -> arrival trip) (M.run (fun () -> sail ~log trip)))
