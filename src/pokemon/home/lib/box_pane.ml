module T = Switch.Timed_press
module B = Box_view

let ( let* ) = Result.bind

type fill = Empty | Holds_pokemon

let read_ms = 2000
let settle_ms = 500
let unsaved = "; Pokémon HOME left open, unsaved"

let current_box_text () =
  match Option.bind (Effects.read ()) B.number with
  | Some n -> string_of_int n
  | None -> "unread"

let expect_home_box target =
  match
    Effects.await ~timeout_ms:read_ms (fun m -> B.number m = Some target)
  with
  | Holds _ -> Ok ()
  | Timeout ->
      Error
        (Printf.sprintf
           "expected HOME box %d but read %s; Pokémon HOME left open, unsaved"
           target (current_box_text ()))

let expect pred pane msg =
  match Effects.await ~timeout_ms:read_ms (fun m -> pred m pane) with
  | Holds _ -> Ok ()
  | Timeout -> Error (msg ^ "; Pokémon HOME left open, unsaved")

let dpad_col button : T.t = { button; hold_ms = 80; cooldown_ms = 150 }

let fill_of m pane =
  if B.pane_empty m pane then Some Empty
  else if B.pane_occupied m pane then Some Holds_pokemon
  else None

let read_fill pane =
  match Effects.await ~timeout_ms:read_ms (fun m -> fill_of m pane <> None) with
  | Holds m -> fill_of m pane
  | Timeout -> None

let pane_text = function
  | B.Home_box -> "HOME's box"
  | Game_box -> "the game's box"

let confirm_ms = 300

(* Read after the box's page turn settles, and again: both reads agree. *)
let read pane =
  Switch.Switch_presses.wait settle_ms;
  let first = read_fill pane in
  Switch.Switch_presses.wait confirm_ms;
  match (first, read_fill pane) with
  | Some a, Some b when a = b -> Ok a
  | _ ->
      Error
        (Printf.sprintf "%s did not read steadily%s" (pane_text pane) unsaved)

let no_cursor pane =
  Printf.sprintf "the cursor is not on %s%s" (pane_text pane) unsaved

let find_cursor pane =
  match
    Effects.await ~timeout_ms:read_ms (fun m -> B.cursor_slot m pane <> None)
  with
  | Holds m -> (
      match B.cursor_slot m pane with
      | Some slot -> Ok slot
      | None -> Error (no_cursor pane))
  | Timeout -> Error (no_cursor pane)

let expect_cursor slot =
  match Effects.await ~timeout_ms:read_ms (fun m -> B.cursor_at m slot) with
  | Holds _ -> Ok ()
  | Timeout ->
      Error
        (Printf.sprintf "the cursor did not reach %s%s" (B.slot_to_string slot)
           unsaved)

let walk buttons = T.press_all (List.map dpad_col buttons)
let to_game_pane () = T.press_all (T.times B.columns (dpad_col Right))
let to_home_pane () = T.press_all (T.times B.columns (dpad_col Left))

let cursor_probes =
  List.concat_map B.cursor_probes (B.all_slots Home_box @ B.all_slots Game_box)

let mode_press : T.t = { button = ZR; hold_ms = 100; cooldown_ms = 400 }
let max_mode_switches = 3

let ensure_multi_select ~log () =
  let rec go n =
    match Effects.await ~timeout_ms:read_ms B.multi_select with
    | Holds _ -> Ok ()
    | Timeout when n >= max_mode_switches ->
        Error
          "could not activate Green Multi-Select mode; Pokémon HOME left open, \
           unsaved"
    | Timeout ->
        log "Switching cursor to Green Multi-Select mode.";
        T.press mode_press;
        go (n + 1)
  in
  go 0

let select_step button : T.t = { button; hold_ms = 80; cooldown_ms = 140 }
let select_start : T.t = { button = A; hold_ms = 100; cooldown_ms = 260 }
let select_end : T.t = { button = A; hold_ms = 100; cooldown_ms = 350 }
let drop_press : T.t = { button = A; hold_ms = 100; cooldown_ms = 480 }

(* The selection's first A starts it, its last ends it. *)
let selection_presses presses =
  let last = List.length presses - 1 in
  List.mapi
    (fun i button ->
      if i = 0 then select_start
      else if i = last then select_end
      else select_step button)
    presses

let select presses = T.press_all (selection_presses presses)
let select_full_box corner = select (Cursor_route.selection corner)
let drop_box () = T.press drop_press
let cancel_press : T.t = { button = B; hold_ms = 100; cooldown_ms = 480 }
let cancel_hold () = T.press cancel_press

let await_drop from =
  let into : B.pane =
    match from with B.Home_box -> Game_box | Game_box -> Home_box
  in
  let landed m = B.pane_empty m from && B.pane_occupied m into in
  match
    Effects.await ~timeout_ms:read_ms (fun m ->
        Home_menus.message_box m || landed m)
  with
  | Holds m ->
      if Home_menus.message_box m then Home_message.message m else Landed
  | Timeout -> Not_landed

let home_boxes = 300

let shortest_delta ~current ~target =
  let half = home_boxes / 2 in
  let raw = (target - current) mod home_boxes in
  let pos = if raw < 0 then raw + home_boxes else raw in
  if pos > half then pos - home_boxes else pos

let page_press button : T.t = { button; hold_ms = 100; cooldown_ms = 350 }
let page button n = T.press_all (T.times n (page_press button))
let max_pages = 10
let box_rounds = 30

let goto_home_box target =
  let rec go n =
    let* current = Box_moves.read_home_number () in
    let d = shortest_delta ~current ~target in
    if d = 0 then Ok ()
    else if n >= box_rounds then
      Error (Printf.sprintf "HOME box %d not reached (on %d)" target current)
    else (
      page (if d > 0 then Wire.R else Wire.L) (min (abs d) max_pages);
      Switch.Switch_presses.wait settle_ms;
      go (n + 1))
  in
  go 0
