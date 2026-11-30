open Frlg_readers
module M = Menu_input

(* The fork's press: 160 ms held. *)
let press button = M.press button

(* The fork's tap: 160 ms held, 400 ms after. *)
let tap_after_ms = 400
let tap button = M.press ~cooldown_ms:tap_after_ms button

let wait ms =
  ignore (Effects.submit [ Wire.Wait { wait_ms = ms } ] : Wire.batch_done)

(* The fork's wait_drawn(): the screen awaited, then 500 ms to finish
   drawing. *)
let drawn_ms = 500

let wait_drawn ~timeout_ms holds =
  match Effects.await ~timeout_ms holds with
  | Timeout -> false
  | Holds _ ->
      wait drawn_ms;
      true

let menu_timeout_ms = 5000

(* B on a member's menu: it is gone the next frames; checked for 3 s. *)
let close_check_ms = 100
let close_checks = 30

(* The slot the party menu's cursor is on. *)
type cursor = { mutable slot : int }

let open_party ~log cursor () =
  match M.run Party_actions.open_party with
  | Error (cause : Pokemon_engine.Failure.cause) ->
      log (Printf.sprintf "Party: %s (%s)." cause.detail cause.code);
      None
  | Ok () ->
      (* The cursor on the lead, as the fork's read_party_summary() does. *)
      tap Wire.Left;
      let members =
        Option.fold ~none:0 ~some:Party_menu.members (Effects.read ())
      in
      cursor.slot <- 1;
      Some members

(* The party menu's UP and DOWN step one member, through CANCEL past the
   ends; a scan never goes past them. *)
let rec move_cursor cursor slot =
  if cursor.slot < slot then (
    tap Wire.Down;
    cursor.slot <- cursor.slot + 1;
    move_cursor cursor slot)
  else if cursor.slot > slot then (
    tap Wire.Up;
    cursor.slot <- cursor.slot - 1;
    move_cursor cursor slot)

let open_member_menu cursor slot =
  move_cursor cursor slot;
  press Wire.A;
  wait_drawn ~timeout_ms:menu_timeout_ms Party_actions.member_menu

let read_member_menu ~log cursor () =
  let menu = Member_menu_moves.read () in
  (match menu with
  | Some m when Member_menu_moves.all_read m -> ()
  | Some _ | None ->
      log (Printf.sprintf "Party: slot %d's menu isn't read." cursor.slot));
  menu

let menu_gone () =
  match Effects.read () with
  | Some m -> not (Party_actions.member_menu m)
  | None -> false

let close_member_menu () =
  press Wire.B;
  let rec check n =
    n < close_checks
    &&
    (wait close_check_ms;
     menu_gone () || check (n + 1))
  in
  check 0

let close ~log () =
  match M.run (fun () -> M.close_to_overworld ~label:"field move" ~log) with
  | Ok () -> ()
  | Error cause ->
      log (Printf.sprintf "Party: %s (%s)." cause.detail cause.code)

let make ~log : Field_move_use.game_steps =
  let cursor = { slot = 1 } in
  {
    open_party = open_party ~log cursor;
    open_member_menu = open_member_menu cursor;
    read_member_menu = read_member_menu ~log cursor;
    close_member_menu;
    close = close ~log;
  }
