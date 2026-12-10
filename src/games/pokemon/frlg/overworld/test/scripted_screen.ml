(* FireRed's screens on the shared Screen_timeline, for the FRLG overworld and
   action tests in place of a daemon: each screen a recorded frame's probes
   (the readers' fixtures: mGBA, and Switch captures for the screens no mGBA
   recording has yet), so the code under test reads them through the FRLG
   readers; UP and DOWN move a menu's cursor. Like the walker's
   Scripted_interrupts, but the frames are real readers' input. *)

module T = Grid_sim_fixtures.Screen_timeline

type screen =
  | Overworld
  | Town  (** Another place's overworld: where a Fly lands. *)
  | Dialog
  | Dialog_arrow  (** A text page done: its advance arrow shows. *)
  | Question  (** A Yes/No box over the text box (a Switch capture). *)
  | Battle
  | Flash  (** A wild battle's flash: the overworld with its middle darkened. *)
  | Faint_flash
      (** A flash too faint for the flash reader (below its 0.88 dip), not for
          the leg's end watch (0.93). *)
  | Black
  | Start_menu of int  (** Its cursor on this row, from 0. *)
  | Party of int
      (** This slot (from 1) selected; MIMIEN (slot 3) holds Retro Mail, as
          before mg-05's battle. *)
  | Party_after_recycle
      (** The party after mg-05's Recycle (mGBA, Route 16, 2026-11-23), slot 1
          selected: MIMIEN (slot 3) shows the held-item mark, not mail. *)
  | Member_menu of int
      (** A party member's own menu over the party (SUMMARY, SWITCH, MAIL,
          CANCEL), its cursor on this row from 0. *)
  | Bag_items of (string * int) list
      (** The bag's Items pocket, cursor on the top row, its list these items
          and counts (["REVIVE"], 2), then CANCEL: the text reader reads them
          and nothing else on the list's rows. *)
  | Item_menu
      (** An item's action menu over the bag (mGBA, mg-04 testing run 6: the
          Escape Rope's USE, GIVE, TOSS, CANCEL). *)
  | Mart_list of int
      (** A Mart's BUY list with the money box (a Switch capture), the money's
          digit cells reading this amount. *)
  | Mart_quantity of int
      (** The clerk's "How many would you like?" (the text box capture), the
          quantity box's ["×NN"] reading this quantity. *)
  | Summary of string
      (** The summary's info page (a Switch capture) showing this species name
          (["ABRA"]): the text reader's species line reads it and no other. *)
  | Summary_at of string * int
      (** The same page showing this species name and this level in its top
          left: the species line and the level's digit cells read them. *)
  | Summary_page of {
      page : int;  (** 1 (info), 2 (skills) or 3 (moves) *)
      species : string;  (** [""]: the info page's text not drawn yet *)
      level : int;
      moves : string list;  (** names (["SURF"]), on the moves page *)
    }
      (** A member's summary on this page (Switch captures of each page): the
          info page's species line and level cells read [species] and [level],
          the moves page's rows [moves]. *)
  | Title  (** The title screen, "PRESS START" (mGBA). *)
  | Load_menu  (** CONTINUE over NEW GAME after the title (mGBA). *)
  | Recap  (** "Previously on your quest" after CONTINUE (mGBA). *)
  | Seagallop_list of int
      (** The Seagallop sailor's list at One Island's harbor (mGBA), its arrow
          on this row from 0: TWO ISLAND, THREE ISLAND, EXIT. *)

let screen_name = function
  | Overworld -> "overworld"
  | Town -> "town"
  | Dialog -> "dialog"
  | Dialog_arrow -> "dialog arrow"
  | Question -> "question"
  | Battle -> "battle"
  | Flash -> "flash"
  | Faint_flash -> "faint flash"
  | Black -> "black"
  | Start_menu row -> Printf.sprintf "start menu row %d" row
  | Party slot -> Printf.sprintf "party slot %d" slot
  | Party_after_recycle -> "party after recycle"
  | Member_menu row -> Printf.sprintf "member menu row %d" row
  | Bag_items _ -> "bag items"
  | Item_menu -> "item menu"
  | Mart_list money -> Printf.sprintf "mart list $%d" money
  | Mart_quantity q -> Printf.sprintf "mart quantity %d" q
  | Summary name -> "summary " ^ name
  | Summary_at (name, level) -> Printf.sprintf "summary %s Lv %d" name level
  | Summary_page { page; species; level; _ } ->
      Printf.sprintf "summary page %d %s Lv %d" page species level
  | Title -> "title"
  | Load_menu -> "load menu"
  | Recap -> "recap"
  | Seagallop_list row -> Printf.sprintf "seagallop list row %d" row

(* The fixture images each screen is read from; a screen merges the probes of
   every fixture file that has its image. *)
let image = function
  | Overworld -> "mail-glitch-04/overworld__none.png"
  | Town -> "mail-glitch-04/mg05-overworld__none.png"
  | Dialog -> "screenshots-779/20261122-003725-01.01__dialog.png"
  | Battle -> "mail-glitch-04/mg05-recycle-3__battle.png"
  | Flash | Faint_flash -> "mail-glitch-04/overworld__none.png"
  | Black -> "mail-glitch-04/recap__black.png"
  | Start_menu 0 -> "mail-glitch-04/pause-menu__start0.png"
  | Start_menu _ -> "mail-glitch-04/mg05-start-menu__start1.png"
  | Party _ ->
      "mail-glitch-04/mg05-party__party-slot1-members6-held1-held2-mail3.png"
  | Party_after_recycle ->
      "mail-glitch-route16/final-party__party-slot1-members6-held1-held3.png"
  | Dialog_arrow -> "screenshots-779/20261122-121507-17.04__dialog-arrow.png"
  | Question -> "AdvanceWhiteDialogDetector/Eng-Select_False__dialog-choice.png"
  | Member_menu _ -> "mail-glitch-04/mg05-mimien-menu__none.png"
  | Bag_items _ -> "emu-1/20261122-024507-05.04__bag-items-row0.png"
  | Item_menu -> "mg04-escape-rope/item-menu-escape-rope__itemmenu.png"
  | Mart_list _ -> "ItemListReader/MartBuyList_eng__money.png"
  | Mart_quantity _ -> "screenshots-779/20261122-003725-01.01__dialog.png"
  | Summary _ | Summary_at _ -> "captures/sm3_s1__summary1-shiny.png"
  | Summary_page { page; _ } ->
      (* The Squirtle of these captures is shiny: pages 1 and 2 show the star. *)
      Printf.sprintf "captures/sm3_s%d__summary%d%s.png" page page
        (if page <= 2 then "-shiny" else "")
  | Title -> "mail-glitch-04/continue__none.png"
  | Load_menu -> "mail-glitch-04/save-select__loadmenu.png"
  | Recap -> "mail-glitch-04/location__none.png"
  | Seagallop_list row ->
      Printf.sprintf "seagallop-one-island/list-row%d__seagallop%d.png" row row

(* Copied next to the test by its dune rules. *)
let fixtures =
  List.concat_map Image_probe_fixtures.read_image_probes
    [
      "mgba.probes.jsonl";
      "menus.mgba.probes.jsonl";
      "switch.probes.jsonl";
      "menus.switch.probes.jsonl";
    ]

let same_shot a b =
  (* The two fixture files name an image by different folders and tags. *)
  let stem s =
    let base = Filename.basename s in
    match String.index_opt base '_' with
    | Some i when i + 1 < String.length base && base.[i + 1] = '_' ->
        String.sub base 0 i
    | _ -> base
  in
  stem a = stem b

let find_probes screen =
  match
    List.filter (fun (name, _) -> same_shot name (image screen)) fixtures
  with
  | [] -> failwith ("no fixture for " ^ image screen)
  | found -> List.concat_map snd found

(* The darkest frame of run 4's flash (mg-04, mGBA, 2026-11-23) had 0.56 of
   the overworld's brightness in the middle of the screen. *)
let flash_share = 0.56

(* Between the flash reader's 0.88 and the leg's end watch's 0.93. *)
let faint_flash_share = 0.9

let darken ~share (id, (r : Wire.probe_result)) =
  match r with
  | Color_stats { mean; stddev } when id = "fade" ->
      let scale c = c *. share in
      ( id,
        Wire.Color_stats
          {
            mean = { r = scale mean.r; g = scale mean.g; b = scale mean.b };
            stddev;
          } )
  | _ -> (id, r)

(* A cursor elsewhere than the recorded frame's: the arrow's share moved to
   another row of a Cursor_column, or the orange border to another slot. *)
let arrow_on ~prefix ~row probes =
  let id i = Printf.sprintf "%s.row%d" prefix i in
  let arrow =
    List.fold_left
      (fun best (pid, r) ->
        match r with
        | Wire.Color_count { fraction; _ }
          when String.starts_with ~prefix:(prefix ^ ".row") pid ->
            Float.max best fraction
        | _ -> best)
      0. probes
  in
  List.map
    (fun (pid, r) ->
      match r with
      | Wire.Color_count c when String.starts_with ~prefix:(prefix ^ ".row") pid
        ->
          ( pid,
            Wire.Color_count
              { c with fraction = (if pid = id row then arrow else 0.) } )
      | _ -> (pid, r))
    probes

let border_on ~slot probes =
  let selected = List.assoc "party.selected1" probes
  and plain = List.assoc "party.selected2" probes in
  List.map
    (fun (pid, r) ->
      match String.starts_with ~prefix:"party.selected" pid with
      | true ->
          ( pid,
            if pid = Printf.sprintf "party.selected%d" slot then selected
            else plain )
      | false -> (pid, r))
    probes

(* The recorded member menu has four rows; the reader counts them from the
   bottom. *)
let member_menu_rows = 4

(* The recorded "overworld" frame (mail-glitch-04/overworld.png) is the load
   menu, as its screen fixture's tag says: it stands in for an overworld only
   for the readers that subscribe there, so its load-menu probes are dropped. *)
let not_load_menu = function
  | Overworld | Flash | Faint_flash ->
      List.filter (fun (id, _) ->
          not (String.starts_with ~prefix:"load_menu." id))
  | _ -> Fun.id

let screen_probes screen =
  let p = not_load_menu screen (find_probes screen) in
  match screen with
  | Flash -> List.map (darken ~share:flash_share) p
  | Faint_flash -> List.map (darken ~share:faint_flash_share) p
  | Start_menu row -> arrow_on ~prefix:"start_menu" ~row p
  | Party slot -> border_on ~slot p
  | Member_menu row ->
      arrow_on ~prefix:"member_menu" ~row:(member_menu_rows - 1 - row) p
  | _ -> p

let cache = Hashtbl.create 8

let probes screen =
  match Hashtbl.find_opt cache screen with
  | Some p -> p
  | None ->
      let p = screen_probes screen in
      Hashtbl.add cache screen p;
      p

type press = T.press = {
  buttons : Wire.button list;
  at_ms : int;
  hold_ms : int;
  index : int;
}

(* The timeline's fields, in scope here for the tests that read them. *)
type 'screen timeline = 'screen T.t = {
  game : 'screen T.game;
  frame_ms : int;
  input_delay_ms : int;
  capture_latencies_ms : int list;
  mutable clock_ms : int;
  mutable seq : int;
  mutable shows : (int * 'screen) list;
  mutable presses : press list;
  mutable react : 'screen T.t -> press -> unit;
  mutable subscribed : string list;
  mutable more_probes :
    subscribed:string list -> 'screen -> (string * Wire.probe_result) list;
}

type t = screen timeline

let show = T.show
let screen_at = T.screen_at

let same_menu a b =
  match (a, b) with
  | Start_menu _, Start_menu _ | Party _, Party _ | Member_menu _, Member_menu _
    ->
      true
  | a, b -> a = b

let shown_since t ms = T.shown_since t ~same:same_menu ms
let latency_of = T.latency_of
let start_menu_rows = 7
let party_slots = 6

(* UP or DOWN on a menu with a cursor moves it a row (no wrap), once the menu
   has shown {!input_delay_ms}: the game drops a tap before. *)
let move_cursor t (p : press) =
  let step =
    match p.buttons with [ Wire.Down ] -> 1 | [ Wire.Up ] -> -1 | _ -> 0
  in
  let clamp low high v = max low (min high v) in
  let taken = p.at_ms - shown_since t p.at_ms >= t.input_delay_ms in
  let moved =
    match screen_at t p.at_ms with
    | Start_menu row ->
        Some (Start_menu (clamp 0 (start_menu_rows - 1) (row + step)))
    | Party slot -> Some (Party (clamp 1 party_slots (slot + step)))
    | Member_menu row ->
        Some (Member_menu (clamp 0 (member_menu_rows - 1) (row + step)))
    | _ -> None
  in
  let latency = latency_of t p in
  match moved with
  | Some s when step <> 0 && taken -> show t ~at_ms:(p.at_ms + 1 + latency) s
  | _ -> ()

(* A text line's template probe ("<line>/<text>"): a perfect match for the
   species the summary shows on its line, far off for every other candidate
   and on every other screen. *)
let species_line = "summary_species/"
let far_off = 0.3

(* The bag list's lines: each item's name ("bag.<row>/<NAME>"), CANCEL after
   them, and its count's digits, ones first ("bag_count.<row>.<k>/<digit>"). *)
let bag_lines items =
  let names = List.map fst items @ [ "CANCEL" ] in
  let name_ids = List.mapi (Printf.sprintf "bag.%d/%s") names in
  let digit_ids row (_, count) =
    let digits = string_of_int count in
    let n = String.length digits in
    List.init n (fun k ->
        Printf.sprintf "bag_count.%d.%d/%c" row k digits.[n - 1 - k])
  in
  name_ids @ List.concat (List.mapi digit_ids items)

(* The level's digit cells, from the left ("summary_level.<k>/<digit>"). *)
let level_lines level =
  String.to_seq (string_of_int level)
  |> List.of_seq
  |> List.mapi (Printf.sprintf "summary_level.%d/%c")

(* The full Start menu's names, row by row ("start_menu_name.<row>/<NAME>");
   row 3, the player's name, reads as none. *)
let start_menu_lines =
  List.mapi
    (Printf.sprintf "start_menu_name.%d/%s")
    [ "POKéDEX"; "POKéMON"; "BAG"; "-"; "SAVE"; "OPTION"; "EXIT" ]

(* The moves page's rows ("summary_move.<row>/<NAME>"). *)
let move_lines moves = List.mapi (Printf.sprintf "summary_move.%d/%s") moves

(* A Mart's money, ones first ("mart_money.<k>/<digit>"), and its quantity
   box's two cells from the left ("mart_quantity.<k>/<digit>"). *)
let mart_money_lines money =
  let digits = string_of_int money in
  let n = String.length digits in
  List.init n (fun k -> Printf.sprintf "mart_money.%d/%c" k digits.[n - 1 - k])

let mart_quantity_lines q =
  let digits = Printf.sprintf "%02d" q in
  List.init 2 (fun k -> Printf.sprintf "mart_quantity.%d/%c" k digits.[k])

let text_line id =
  String.starts_with ~prefix:"start_menu_name" id
  || String.starts_with ~prefix:"summary_move" id
  || String.starts_with ~prefix:species_line id
  || String.starts_with ~prefix:"bag" id
  || String.starts_with ~prefix:"summary_level" id
  || String.starts_with ~prefix:"mart_" id

let text_result screen id =
  let shown =
    match screen with
    | Summary name -> id = species_line ^ name
    | Summary_at (name, level) ->
        id = species_line ^ name || List.mem id (level_lines level)
    | Summary_page { page = 1; species; level; _ } when species <> "" ->
        id = species_line ^ species || List.mem id (level_lines level)
    | Summary_page { page = 3; moves; _ } -> List.mem id (move_lines moves)
    | Bag_items items -> List.mem id (bag_lines items)
    | Start_menu _ -> List.mem id start_menu_lines
    | Mart_list money -> List.mem id (mart_money_lines money)
    | Mart_quantity q -> List.mem id (mart_quantity_lines q)
    | _ -> false
  in
  ( id,
    Wire.Template_match
      { score = (if shown then 0. else far_off); x = 0.; y = 0. } )

let text_probes subscribed screen =
  List.filter_map
    (fun id -> if text_line id then Some (text_result screen id) else None)
    subscribed

let game =
  {
    T.initial = Overworld;
    probes = (fun ~subscribed s -> probes s @ text_probes subscribed s);
    on_press = move_cursor;
  }

let create ?react ?frame_ms ?input_delay_ms ?capture_latencies_ms () =
  T.create ~game ?react ?frame_ms ?input_delay_ms ?capture_latencies_ms ()

let run = T.run
let presses_text = T.presses_text
let is_dpad = T.is_dpad
let holds_dpad = T.holds_dpad
