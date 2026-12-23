open Frlg_readers
module M = Menu_input

let confirm_ms = 1000
let max_confirms = 3

type column = { what : string; read : Effects.measurements -> int option }

let start_menu =
  { what = "the Start menu's cursor"; read = Start_menu.cursor_row }

let party = { what = "the party's cursor"; read = Party_menu.selected_slot }

let member_menu =
  { what = "the member's menu cursor"; read = Member_menu.cursor_row }

module Steps = Frlg_menu_cursor.Cursor_steps

(* Each step reads the row, taps once toward [row] and waits for the row to
   change; a tap that changed nothing is tapped again. *)
let move_to ~code column row =
  match Steps.step_to ~tap:(fun b -> M.taps b 1) column.read row with
  | Reached -> ()
  | Unread -> M.fail code (column.what ^ " did not show")
  | Stuck at ->
      M.fail code (Printf.sprintf "%s stayed on %d, not %d" column.what at row)

(* A again while the screen it opens does not show. *)
let confirm ~code what taken =
  M.press_until ~max_presses:max_confirms ~code what Wire.A
    ~cooldown_ms:confirm_ms taken

let choose ~code column row ~taken =
  move_to ~code column row;
  confirm ~code (column.what ^ " taken") taken

let start_menu_taken m =
  (not (Start_menu.start_menu_open m)) || Dialog.dialog_up m

let open_start_menu () =
  M.press_until ~max_presses:max_confirms ~code:"no_start_menu" "the Start menu"
    Wire.Start ~cooldown_ms:confirm_ms Start_menu.start_menu_open

(* Rows of the full menu (POKéDEX at 0) the menu's top row moves them by:
   the Safari Zone's RETIRE adds one; a menu before the Pokédex starts at
   POKéMON, one before any Pokémon at BAG. *)
let row_shift = function
  | Some "RETIRE" -> 1
  | Some "POKéMON" -> -1
  | Some "BAG" -> -2
  | _ -> 0

let start_menu_has_party () = Start_menu_names.read_row 0 <> Some "BAG"

let choose_start_menu_row row =
  let actual = row + row_shift (Start_menu_names.read_row 0) in
  choose ~code:"no_start_menu" start_menu actual ~taken:start_menu_taken

let open_start_menu_row row =
  open_start_menu ();
  choose_start_menu_row row
