(* Why the search reads the page after each pass through Route 7's gate
   (pokefirered src/roamer.c, src/overworld.c): a warp sends the roamer to a
   random route set's first map other than its own (RoamerMoveToOtherLocation
   Set, Route 7 one time in 24), a border crossing to a neighbour in its set
   (RoamerMove, 15 in 16), and nothing else moves it, menus and battles fled
   included. So the grass is walked only when it is on Route 7, then spun until
   it comes (a quarter of the battles there). Going to it cannot work: every
   warp or border on the way moves it again. *)

open Frlg_readers
module M = Menu_input
module Entry = Pokedex_entry

let page_ms = 1000
let read_timeout_ms = 3000
let reread_ms = 100
let area_timeout_ms = 5000

(* Two reads that agree: the markers' sprite shows a frame after the map. *)
let rec read_until deadline previous =
  let now = Option.map Pokedex_area.roamer_route (Effects.read ()) in
  match (now, previous) with
  | Some r, Some p when r = p -> r
  | _ when Effects.now () > deadline -> None
  | _ ->
      Switch.Switch_presses.wait reread_ms;
      read_until deadline now

let open_area () =
  M.press Wire.A;
  Switch.Switch_presses.wait page_ms;
  M.press Wire.A;
  ignore
    (M.await_screen ~timeout_ms:area_timeout_ms ~code:"no_area_page"
       "the Pokedex's AREA page" Pokedex_area.area_shown)

(* B to the entry page, B to the list. *)
let back_to_list () =
  M.press Wire.B;
  Switch.Switch_presses.wait page_ms;
  M.press Wire.B;
  ignore
    (M.await_screen ~code:"not_closed" "the Pokedex's list after AREA"
       Pokedex_list.list_shown)

let area_of (steps : Entry.game_steps) ~row ~name =
  match steps.entry_on ~row ~name with
  | Some Entry.Not_seen -> Error (name ^ " is not seen")
  | None -> Error (name ^ "'s row did not read")
  | Some (Seen | Caught) ->
      open_area ();
      let route = read_until (Effects.now () +. float read_timeout_ms) None in
      back_to_list ();
      Ok route

let on_list steps ~number ~name =
  match Entry.seek_number steps ~number with
  | Error e -> Error e
  | Ok None -> Error (Printf.sprintf "the list ends above No%03d" number)
  | Ok (Some row) -> area_of steps ~row ~name

let logged ~log ~name = function
  | Ok (Some n) -> log (Printf.sprintf "Roamer: %s is on Route %d." name n)
  | Ok None -> log ("Roamer: " ^ name ^ "'s AREA page marks no one route.")
  | Error e -> log ("Roamer: " ^ name ^ "'s AREA page unread: " ^ e ^ ".")

let read ~log ~number ~name =
  let steps = Pokedex_entry_steps.make ~national:true ~log () in
  steps.open_list ();
  let r = on_list steps ~number ~name in
  logged ~log ~name r;
  steps.close_list ();
  r

(* A list or a row that did not read closed the Pokédex behind it (logged); a
   step that failed left it open. *)
let or_back_out ~log = function
  | Ok (Ok route) -> Ok route
  | Ok (Error (_ : string)) -> Ok None
  | Error cause ->
      log
        ("Roamer: "
        ^ Pokemon_engine.Failure.cause_to_string cause
        ^ "; closing the Pokedex.");
      Result.map (fun () -> None) (Pokedex_back_out.run ~log)

let probed_read ~log ~number ~name =
  let read () = read ~log ~number ~name in
  Menu_step.result (fun () ->
      Effects.with_probes (Pokedex_list.probes @ Pokedex_area.probes) read)

let route ~log slug =
  let species = Text_data.species_names () in
  match
    (Entry.national_number_of species slug, List.assoc_opt slug species)
  with
  | Some number, Some name -> or_back_out ~log (probed_read ~log ~number ~name)
  | _ ->
      Error
        (Pokemon_engine.Failure.cause ~repeats:true "roamer_area_unread"
           (slug ^ " is no Pokedex species"))
