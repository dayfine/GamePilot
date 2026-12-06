module T = Switch.Timed_press
module B = Box_view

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

let first_slot pane : B.slot = { pane; row = 0; col = 0 }

let cursor_in pane =
  match
    Effects.await ~timeout_ms:read_ms (fun m -> B.cursor_slot m pane <> None)
  with
  | Holds m -> B.cursor_slot m pane
  | Timeout -> None

let cursor_on_first pane =
  match
    Effects.await ~timeout_ms:read_ms (fun m -> B.cursor_at m (first_slot pane))
  with
  | Holds _ -> Ok ()
  | Timeout ->
      Error
        (Printf.sprintf "the cursor did not reach %s%s"
           (B.slot_to_string (first_slot pane))
           unsaved)

(* After a drop the cursor sits on the dropped group's first Pokémon, not on
   the box's first slot: bring it back before selecting a whole box. *)
let cursor_to_first ~log pane =
  match cursor_in pane with
  | None ->
      Error
        (Printf.sprintf "the cursor is not on %s%s" (pane_text pane) unsaved)
  | Some { row = 0; col = 0; _ } -> Ok ()
  | Some s ->
      log
        (Printf.sprintf "The cursor is on %s: moving it to row 1 column 1."
           (B.slot_to_string s));
      T.press_all (T.times s.row (dpad_col Up) @ T.times s.col (dpad_col Left));
      cursor_on_first pane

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

let pickup_cmds =
  (select_start :: T.times (B.columns - 1) (select_step Right))
  @ T.times (B.slot_rows - 1) (select_step Down)
  @ [ select_end ]

let pickup_full_box () = T.press_all pickup_cmds
let drop_box () = T.press drop_press
