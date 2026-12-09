(* The fork's steps: A on the title and the controls pages until a message
   box, then A every 1.5 s on any message box whatever it shows (the arrow at
   the end of Oak's lines may be missed); the player's keyboard gets the empty
   name confirmed (START jumps to OK), which the game names by its default; the
   rival's name list gets its first preset name (GREEN in FireRed), read by
   {!Frlg_readers.Rival_name_list}, and a keyboard opened instead gets the empty
   name too. The bedroom is the overworld once no box shows for 3 s. *)

open Frlg_readers
module M = Menu_input

let poll_ms = 300
let intro_a_every_ms = 1500.
let intro_quiet_ms = 3000.
let intro_stuck_ms = 15000.
let intro_timeout_ms = 600000.
let title_presses = 80
let title_release_ms = 1340
let dialog_a_ms = 200
let stray_keys = 8
let stray_key_ms = 340
let start_ms = 500
let confirm_ms = 2000
let list_tap_ms = 300
let rival_preset_tries = 3
let first_preset_row = 1

type t = {
  log : string -> unit;
  mutable last_dialog : float;
  mutable last_press : float;
  mutable dialog_seen : bool;
  mutable keyboards_seen : int;
  mutable presets_picked : int;
}

type screen = Keyboard | Rival_list of int | Other

type name_step =
  | Player_keyboard
  | Rival_keyboard
  | Rival_preset of int
  | None_

let name_step screen ~keyboards_seen ~presets_picked =
  match screen with
  | Keyboard -> if keyboards_seen = 0 then Player_keyboard else Rival_keyboard
  | Rival_list row
    when keyboards_seen > 0 && presets_picked < rival_preset_tries ->
      Rival_preset row
  | Rival_list _ | Other -> None_

let probes =
  Dialog.yes_no_probes @ Naming_screen.probes @ Rival_name_list.probes
  @ Screen_facts.probes @ Start_menu.probes

let press ?(cooldown_ms = 0) button = M.press ~cooldown_ms button
let wait ms = Switch.Switch_presses.wait ms

(* The title, then the controls pages, which A turns, up to a message box. *)
let press_a_until_dialog () =
  M.press_until ~max_presses:title_presses ~code:"new_game_no_message"
    "a message after the title screen" Wire.A ~cooldown_ms:title_release_ms
    Dialog.dialog_up

(* B deletes whatever a stray A typed; the cursor stays on its key. *)
let clear_stray_keys () =
  for _ = 1 to stray_keys do
    press ~cooldown_ms:stray_key_ms Wire.B
  done

(* The empty name, confirmed: START jumps to OK, A takes it, and the game
   names the player (or the rival) by its default. *)
let confirm_empty_name t =
  clear_stray_keys ();
  t.log "New game: the keyboard, confirming an empty name.";
  press ~cooldown_ms:start_ms Wire.Start;
  press ~cooldown_ms:confirm_ms Wire.A

(* Row 1 is the first preset name. The cursor is read again before A, so a
   dropped press is made up on the next look. *)
let pick_rival_preset t row =
  if row <> first_preset_row then (
    t.log
      (Printf.sprintf
         "New game: the rival's name list, cursor on row %d, moving to the \
          first preset name."
         row);
    let button = if row < first_preset_row then Wire.Down else Wire.Up in
    for _ = 1 to abs (row - first_preset_row) do
      press ~cooldown_ms:list_tap_ms button
    done)
  else (
    t.log "New game: the rival's name list, picking the first preset name.";
    press ~cooldown_ms:confirm_ms Wire.A;
    t.presets_picked <- t.presets_picked + 1)

let screen_of t m =
  if Option.is_some (Naming_screen.page m) then Keyboard
  else if t.keyboards_seen > 0 then
    (* The list shows over a message box: looked for before the A every
       1.5 s, which would open the keyboard. *)
    match Rival_name_list.cursor_row m with
    | Some row -> Rival_list row
    | None -> Other
  else Other

(* True if a keyboard or the rival's name list showed and was handled. *)
let names t m =
  match
    name_step (screen_of t m) ~keyboards_seen:t.keyboards_seen
      ~presets_picked:t.presets_picked
  with
  | Player_keyboard ->
      t.keyboards_seen <- t.keyboards_seen + 1;
      confirm_empty_name t;
      true
  | Rival_keyboard ->
      t.keyboards_seen <- t.keyboards_seen + 1;
      t.log
        "New game: the rival's keyboard opened, so the name list was missed.";
      confirm_empty_name t;
      true
  | Rival_preset row ->
      pick_rival_preset t row;
      true
  | None_ -> false

(* No message box and no keyboard: a fade, a pause in the speech, or the
   bedroom. START does nothing in the intro. *)
let quiet t m now =
  let black = (Screen_facts.of_measurements m).fade = Black in
  if black || (not t.dialog_seen) || now -. t.last_dialog < intro_quiet_ms then (
    wait poll_ms;
    false)
  else if Game_save.overworld_shows () then true
  else (
    if now -. t.last_press > intro_stuck_ms then (
      t.log "New game: nothing known on screen, pressing A.";
      press Wire.A;
      t.last_press <- Effects.now ());
    false)

let on_dialog t now =
  t.dialog_seen <- true;
  t.last_dialog <- now;
  if now -. t.last_press >= intro_a_every_ms then (
    press ~cooldown_ms:dialog_a_ms Wire.A;
    t.last_press <- now)
  else wait poll_ms

(* True once the bedroom shows. *)
let step t =
  let now = Effects.now () in
  match Effects.read () with
  | None ->
      wait poll_ms;
      false
  | Some m when names t m ->
      t.last_dialog <- Effects.now ();
      t.last_press <- t.last_dialog;
      false
  | Some m when Option.is_some (Dialog.yes_no_cursor m) || Dialog.dialog_up m ->
      on_dialog t now;
      false
  | Some m -> quiet t m now

let rec loop t ~deadline =
  if Effects.now () > deadline then
    M.fail "new_game_timeout" "still in the intro after 10 minutes"
  else if step t then t.log "New game: the bedroom."
  else loop t ~deadline

let body ~log () =
  log "New game: from the title screen, as the boy.";
  press_a_until_dialog ();
  let now = Effects.now () in
  let t =
    {
      log;
      last_dialog = now;
      last_press = now;
      dialog_seen = false;
      keyboards_seen = 0;
      presets_picked = 0;
    }
  in
  loop t ~deadline:(now +. intro_timeout_ms)

let play ~log () = M.run (fun () -> Effects.with_probes probes (body ~log))
