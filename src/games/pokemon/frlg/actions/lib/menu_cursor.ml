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

(* START closes the menu as well as opening it, and the picture can run more
   than a second late: the menu one START opened may show only after the next
   has closed it. *)
let late_picture_ms = 2500
let stays_open_ms = 1500

(* Longer than between two STARTs, so a menu the next one opens again is not
   taken for shut; nor is a frame the reader could not read. *)
let stays_shut_ms = 1500
let start_press = Wire.press ~hold_ms:M.button_hold_ms ~cooldown_ms:confirm_ms

let shows_within timeout_ms holds =
  match Effects.await ~timeout_ms holds with
  | Holds _ -> true
  | Timeout -> false

let start_menu_closed m = not (Start_menu.start_menu_open m)

let rec shuts () =
  shows_within stays_open_ms start_menu_closed
  && ((not (shows_within stays_shut_ms Start_menu.start_menu_open)) || shuts ())

(* START until the menu shows: the presses it took, [None] when it never did. *)
let rec press_start n =
  match
    Effects.race [ start_press [ Wire.Start ] ] ~stop:Start_menu.start_menu_open
  with
  | Stopped _ -> Some n
  | Finished _ when n < max_confirms -> press_start (n + 1)
  | Finished _ ->
      if shows_within late_picture_ms Start_menu.start_menu_open then Some n
      else None

let did_not_show () = M.fail "no_start_menu" "the Start menu did not show"

(* The picture is known to run late here: one START, and no second. *)
let reopen_start_menu () =
  ignore (Effects.submit [ start_press [ Wire.Start ] ] : Wire.batch_done);
  if not (shows_within late_picture_ms Start_menu.start_menu_open) then
    did_not_show ()

let open_start_menu () =
  let shown m = Start_menu.start_menu_open m in
  if not (Option.fold ~none:false ~some:shown (Effects.read ())) then
    match press_start 1 with
    | None -> did_not_show ()
    | Some 1 -> ()
    | Some _ -> if shuts () then reopen_start_menu ()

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
