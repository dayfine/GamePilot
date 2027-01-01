(* The fork's steps: A on the title and the controls pages until a message
   box, then A every 1.5 s on any message box whatever it shows (the arrow at
   the end of Oak's lines may be missed); the player's keyboard gets the empty
   name confirmed (START jumps to OK), which the game names by its default; the
   rival's name list gets its first preset name (GREEN in FireRed), read by
   {!Frlg_readers.Rival_name_list}, and a keyboard opened instead gets the empty
   name too. The bedroom is the overworld once no box shows for 3 s. The fork's
   typed name ([player_name] here) and its stop for SID Helper are ported. *)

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

type gender = Boy | Girl

type t = {
  log : string -> unit;
  stop_at_name : bool;
  name : string option;
  gender : gender;
  mutable at_name : bool;
  mutable gender_picked : bool;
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
  Dialog.probes @ Dialog.yes_no_probes @ Naming_screen.probes
  @ Rival_name_list.probes @ Load_menu.probes @ Screen_facts.probes
  @ Start_menu.probes

let press ?(cooldown_ms = 0) button = M.press ~cooldown_ms button
let wait ms = Switch.Switch_presses.wait ms

(* A save's load menu is up. *)
let load_menu () =
  Option.fold ~none:false ~some:Load_menu.load_menu_open (Effects.read ())

(* The title, then the controls pages, which A turns, up to a message box. A
   save's load menu instead: NEW GAME (its options kept), then on to the first
   message. *)
let rec press_a_until_dialog ~log () =
  M.press_until ~max_presses:title_presses ~code:"new_game_no_message"
    "a message after the title screen" Wire.A ~cooldown_ms:title_release_ms
    (fun m -> Dialog.dialog_up m || Load_menu.load_menu_open m);
  if load_menu () then (
    log "New game: a save's load menu; NEW GAME.";
    wait Soft_reset.menu_settle_ms;
    Soft_reset.pick_new_game ();
    press_a_until_dialog ~log ())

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

(* The player's keyboard: the name typed (or left empty), then OK, unless
   stopping there for an OK timed by the SID Finder. *)
let player_name t =
  let steps =
    Naming_entry.screen_game_steps ~max_chars:Naming_entry.player_name_chars
  in
  let typed name =
    clear_stray_keys ();
    Naming_entry.type_chars steps ~max_chars:Naming_entry.player_name_chars name;
    t.log (Printf.sprintf "New game: typed the name \"%s\"." name)
  in
  match (t.stop_at_name, t.name) with
  | true, None ->
      clear_stray_keys ();
      t.at_name <- true
  | true, Some name ->
      typed name;
      t.at_name <- true
  | false, None -> confirm_empty_name t
  | false, Some name ->
      typed name;
      press ~cooldown_ms:start_ms Wire.Start;
      press ~cooldown_ms:confirm_ms Wire.A

(* True if a keyboard or the rival's name list showed and was handled. *)
let names t m =
  match
    name_step (screen_of t m) ~keyboards_seen:t.keyboards_seen
      ~presets_picked:t.presets_picked
  with
  | Player_keyboard ->
      t.keyboards_seen <- t.keyboards_seen + 1;
      player_name t;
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

let should_pick_girl t m =
  t.gender = Girl && (not t.gender_picked) && t.keyboards_seen = 0
  && Dialog.selection_dialog m

let pick_girl t =
  t.log "New game: picking GIRL.";
  press ~cooldown_ms:list_tap_ms Wire.Down;
  press ~cooldown_ms:confirm_ms Wire.A;
  t.gender_picked <- true;
  let now = Effects.now () in
  t.last_dialog <- now;
  t.last_press <- now

(* True once the bedroom shows, or the player's keyboard when stopping there. *)
let step t =
  let now = Effects.now () in
  match Effects.read () with
  | None ->
      wait poll_ms;
      false
  | Some m when names t m ->
      t.last_dialog <- Effects.now ();
      t.last_press <- t.last_dialog;
      t.at_name
  | Some m when should_pick_girl t m ->
      pick_girl t;
      false
  | Some m when Option.is_some (Dialog.yes_no_cursor m) || Dialog.dialog_up m ->
      on_dialog t now;
      false
  | Some m -> quiet t m now

let rec loop t ~deadline =
  if Effects.now () > deadline then
    M.fail "new_game_timeout" "still in the intro after 10 minutes"
  else if step t then
    t.log
      (if t.at_name then "New game: the player's keyboard, OK not pressed."
       else "New game: the bedroom.")
  else loop t ~deadline

let body ~stop_at_name ~name ~gender ~log () =
  log
    (Printf.sprintf "New game: from the title screen, as the %s."
       (match gender with Boy -> "boy" | Girl -> "girl"));
  press_a_until_dialog ~log ();
  let now = Effects.now () in
  let t =
    {
      log;
      stop_at_name;
      name;
      gender;
      at_name = false;
      gender_picked = false;
      last_dialog = now;
      last_press = now;
      dialog_seen = false;
      keyboards_seen = 0;
      presets_picked = 0;
    }
  in
  loop t ~deadline:(now +. intro_timeout_ms)

let run ~stop_at_name ~name ~gender ~log =
  M.run (fun () ->
      Effects.with_probes probes (body ~stop_at_name ~name ~gender ~log))

let play ?name ?(gender = Boy) ~log () =
  run ~stop_at_name:false ~name ~gender ~log

let play_to_name_screen ?name ?(gender = Boy) ~log () =
  run ~stop_at_name:true ~name ~gender ~log

let over_save ?name ?(gender = Boy) ~log () =
  Result.bind
    (M.run (fun () ->
         Effects.with_probes Soft_reset.probes (Soft_reset.to_new_game ~log)))
    (play_to_name_screen ?name ~gender ~log)

let name_option = "player_name"
let gender_option = "gender"

let name_of_options options =
  match Run_options.find options name_option with
  | None | Some "" -> None
  | Some name -> Some name

let gender_of_options options =
  match Run_options.find options gender_option with
  | Some "girl" -> Girl
  | _ -> Boy

let new_game ~log options =
  let name = name_of_options options and gender = gender_of_options options in
  play ?name ~gender ~log ()

let handlers ~log ~options =
  let name = name_of_options options and gender = gender_of_options options in
  [
    ("new_game_over_save", fun _ _ -> over_save ?name ~gender ~log ());
    ( "new_game_to_name_screen",
      fun _ _ -> play_to_name_screen ?name ~gender ~log () );
  ]
