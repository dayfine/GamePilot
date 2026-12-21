open Sv_readers
module B = Pokemon_battle.Battle
open Battle_press

let dialog_cooldown_ms = 250
let move_open_timeout_ms = 2_500

(* A double's next action menu is the partner's when it shows within the same
   wait ({!Double_turn}). *)
let refuse_check_ms = Double_turn.menu_follow_ms

(* How long a battle's wait for its next event presses B before it presses A
   (the talk after the battle), and how long it waits with nothing to press
   before it calls the battle stalled. *)
type waits = { post_battle_a_after_ms : int; idle_limit_ms : int }

let waits = { post_battle_a_after_ms = 65_000; idle_limit_ms = 30_000 }

let overworld_shown () =
  Option.fold ~none:false ~some:Overworld.shown (read_frame ())

let battle_menu () = Option.bind (read_frame ()) Battle_menu.read
let move_menu () = Option.bind (read_frame ()) Battle_move_menu.read

let probes ?(with_hp = false) ?(confirm_intro = false) ?(double = false)
    ?(end_on_dialog = false) ?(wild = false) ~picture () =
  Overworld.probes ~picture
  @ (if confirm_intro || end_on_dialog then Battle_intro.probes ~picture
     else Battle_blackout.probes ~picture)
  @ (if wild then Yes_no.probes ~picture else [])
  @ Battle_menu.probes ~picture
  @ Battle_move_menu.probes ~picture
  @ Battle_party_menu.probes ~picture
  @ (if double then Battle_party_health.probes ~picture else [])
  @ if with_hp then Battle_hp.probes ~picture else []

let confirm_switch_in ~seen_battle =
  match read_frame () with
  | Some m
    when Option.is_some (Battle_party_menu.read m)
         && Option.is_none (Battle_menu.read m) ->
      seen_battle := true;
      `Event B.Switch_in
  | _ -> `Retry

(* A move list left open by a stray A (an intro press that lands as the action
   menu fades in) is backed out of with B: the action menu then chooses the
   move, where the fork's press-A battle would press A on the list. *)
let poll_menu ~seen_battle =
  match read_frame () with
  | Some m when Option.is_some (Battle_menu.read m) ->
      seen_battle := true;
      `Event B.Action_menu
  | Some m when Option.is_some (Battle_party_menu.read m) ->
      confirm_switch_in ~seen_battle
  | Some m when Option.is_some (Battle_move_menu.read m) ->
      seen_battle := true;
      press ~cooldown_ms:settle_ms Wire.B;
      `Retry
  | _ -> `Advance

(* A talk the battle ends at (the fork's dialog-advance check): a dialog box
   with its arrow and no battle screen. *)
let closing_line m =
  Dialog_box.read m = Dialog_box.Finished && not (Battle_intro.battle_screen m)

(* "Use next Pokemon?" after a wild faint: a Yes/No with no battle screen. *)
let use_next_prompt m =
  Yes_no.read m <> Yes_no.Not_shown && not (Battle_intro.battle_screen m)

let confirm holds ev =
  wait_ms settle_ms;
  match read_frame () with
  | Some m when holds m -> `Event ev
  | Some _ | None -> `Retry

let poll_screen ~seen_battle ~end_on_dialog ~wild m =
  if Option.is_some (Battle_menu.read m) then (
    seen_battle := true;
    `Event B.Action_menu)
  else if Option.is_some (Battle_party_menu.read m) then
    confirm_switch_in ~seen_battle
  else if not !seen_battle then poll_menu ~seen_battle
  else if end_on_dialog && closing_line m then
    confirm closing_line B.Battle_over
  else if wild && use_next_prompt m then `Event B.Use_next
  else if Overworld.shown m then (
    wait_ms settle_ms;
    if overworld_shown () then `Event B.Battle_over else `Retry)
  else poll_menu ~seen_battle

(* An evolution after the battle is {!Battle_level_up_steps}' to answer: the
   B pressed below would cancel it. A loss fails the battle once it still
   shows a moment later ({!confirm}). *)
let poll_event ~seen_battle ~end_on_dialog ~wild =
  match read_frame () with
  | Some m when !seen_battle && Evolution_scene.read m = Before ->
      `Event B.Evolution
  | Some m when !seen_battle && Battle_blackout.shown m ->
      confirm Battle_blackout.shown (B.Stalled Battle_blackout.reason)
  | Some m -> poll_screen ~seen_battle ~end_on_dialog ~wild m
  | None -> poll_menu ~seen_battle

(* An intro line is pressed only if it still shows, with no battle screen up,
   a moment later, since the action menu fades in over it. *)
let pressable_line m = Battle_intro.line m && not (Battle_intro.battle_screen m)

let intro_button () =
  match read_frame () with
  | Some m when pressable_line m -> (
      wait_ms settle_ms;
      match read_frame () with
      | Some m when pressable_line m -> Some Wire.A
      | Some _ | None -> None)
  | Some _ | None -> None

(* A dialog box still printing with no battle screen, in a battle that ends at
   one: nothing pressed, so no press skips the line it ends at. *)
let printing_line () =
  match read_frame () with
  | Some m ->
      Dialog_box.read m <> Dialog_box.No_dialog
      && not (Battle_intro.battle_screen m)
  | None -> false

let advance_button ~seen_battle ~confirm_intro ~end_on_dialog ~start now =
  if !seen_battle && end_on_dialog && printing_line () then None
  else if !seen_battle then
    Some
      (if now - start >= waits.post_battle_a_after_ms then Wire.A else Wire.B)
  else if confirm_intro then intro_button ()
  else Some Wire.B

(* Presses the advance button if there is one; the time of the last press. *)
let advance ~seen_battle ~confirm_intro ~end_on_dialog ~start last_press =
  match
    advance_button ~seen_battle ~confirm_intro ~end_on_dialog ~start (now_ms ())
  with
  | Some button ->
      press ~cooldown_ms:dialog_cooldown_ms button;
      now_ms ()
  | None ->
      wait_ms poll_ms;
      last_press

let ms_per_s = 1_000

let stall_reason () =
  Printf.sprintf
    "nothing to press for %d s: no intro line, battle menu or party list"
    (waits.idle_limit_ms / ms_per_s)

let next_event ~seen_battle ~confirm_intro ~end_on_dialog ~wild ~timeout_ms =
  let start = now_ms () in
  let deadline = start + timeout_ms in
  let rec loop last_press =
    match poll_event ~seen_battle ~end_on_dialog ~wild with
    | `Event ev -> ev
    | `Retry -> loop last_press
    | `Advance when now_ms () >= deadline -> B.Timed_out
    (* Waiting with nothing to press is a stall, not a slow screen (for example
       a menu no reader knows). It fails quickly so the run's retry takes
       over. *)
    | `Advance when now_ms () - last_press >= waits.idle_limit_ms ->
        B.Stalled (stall_reason ())
    | `Advance ->
        loop
          (advance ~seen_battle ~confirm_intro ~end_on_dialog ~start last_press)
  in
  loop start

let back_to_battle_menu () =
  press ~cooldown_ms:settle_ms Wire.B;
  ignore (wait_until ~timeout_ms:move_open_timeout_ms battle_menu)

let move_or_action_menu ?(move = move_menu) () =
  if Option.is_some (move ()) then Some `Move
  else if Option.is_some (battle_menu ()) then Some `Action
  else None

(* A double battle's move opens the target screen (the foes' cards, no menu
   rows) once the move menu has slid away; an A pressed before it shows is
   lost. A then takes the default target. No B after: on the partner's action
   menu B takes back the move just chosen. A move menu that never goes is a
   refusal ([false]). *)
let confirm_target () =
  match
    wait_until ~timeout_ms:move_open_timeout_ms Double_move_read.menu_gone
  with
  | Some () ->
      wait_ms settle_ms;
      press ~cooldown_ms:settle_ms Wire.A;
      true
  | None -> false

let refused ~log ~why slot =
  log (Printf.sprintf "SV battle: move slot %d refused (%s)" slot why);
  back_to_battle_menu ();
  B.Refused

(* After a single's move, A then B: a move menu still up is a refusal, an
   action menu the menu backed out to (a refusal, already back on the battle
   menu); nothing is the turn playing. *)
let read_single_choice ~log ~turn slot =
  match wait_until ~timeout_ms:refuse_check_ms move_or_action_menu with
  | Some `Move -> refused ~log ~why:"disabled/0 PP" slot
  | Some `Action ->
      log
        (Printf.sprintf
           "SV battle: move slot %d refused (backed out to action menu)" slot);
      B.Refused
  | None ->
      Double_turn.acted turn ~menu_followed:false;
      B.Chosen

(* After a double's move: a move menu held on [slot] is a refusal, an action
   menu the partner's, nothing the turn playing; read again once. *)
let rec read_double_choice ?(again = true) ~log ~turn slot =
  match
    wait_until ~timeout_ms:refuse_check_ms (Double_move_read.after_choice slot)
  with
  | Some `Move when Double_move_read.refusal_holds slot ->
      refused ~log ~why:"disabled/0 PP" slot
  | Some `Move when again -> read_double_choice ~again:false ~log ~turn slot
  | Some `Action ->
      Double_turn.acted turn ~menu_followed:true;
      B.Chosen
  | Some `Move | None ->
      Double_turn.acted turn ~menu_followed:false;
      B.Chosen

let confirm_move ~log ~double ~turn ~terastallize ~terastallize_every_turn
    ~terastallized slot =
  if terastallize && (terastallize_every_turn || not !terastallized) then (
    log "SV battle: Terastallizing active Pokemon";
    press ~cooldown_ms:settle_ms Wire.R;
    if not terastallize_every_turn then terastallized := true);
  (* The double battle's move menu slides in over the court and drops an A
     pressed while it moves. *)
  if double then wait_ms settle_ms;
  press ~cooldown_ms:settle_ms Wire.A;
  if not double then (
    press ~cooldown_ms:settle_ms Wire.B;
    read_single_choice ~log ~turn slot)
  else if confirm_target () then read_double_choice ~log ~turn slot
  else refused ~log ~why:"its move menu stayed up" slot

let pick_move_slot ~log ~double ~turn ~terastallize ~terastallize_every_turn
    ~terastallized slot =
  if step_cursor ~read:move_menu ~max_steps:4 slot then
    confirm_move ~log ~double ~turn ~terastallize ~terastallize_every_turn
      ~terastallized slot
  else (
    log (Printf.sprintf "SV battle: move slot %d unavailable" slot);
    back_to_battle_menu ();
    B.Refused)

(* The move menu (A on Battle), or one already up with PP digits (an intro A
   can open it), as run_battle_press_A acts on whichever menu shows first. *)
let open_move_menu () =
  let shown () = Option.bind (read_frame ()) Battle_move_menu.shown_with_pp in
  match wait_until ~timeout_ms:settle_ms (move_or_action_menu ~move:shown) with
  | Some `Move -> true
  | Some `Action | None ->
      ignore (step_cursor ~read:battle_menu ~max_steps:4 0);
      press ~cooldown_ms:settle_ms Wire.A;
      Option.is_some (wait_until ~timeout_ms:move_open_timeout_ms move_menu)

let use_move ~log ~double ~turn ~terastallize ~terastallize_every_turn
    ~terastallized ~slot ~target:_ ~expect:_ =
  if open_move_menu () then
    pick_move_slot ~log ~double ~turn ~terastallize ~terastallize_every_turn
      ~terastallized slot
  else B.Not_done "SV move menu did not open"

let active_hp_low () =
  Option.fold ~none:false ~some:Battle_hp.is_low (read_frame ())

(* "Use next Pokemon?": Yes (Up first when No is highlighted), or No with B. *)
let answer_use_next yes =
  if yes then (
    (match Option.map Yes_no.read (read_frame ()) with
    | Some Yes_no.On_no -> press ~cooldown_ms:dialog_cooldown_ms Wire.Up
    | Some (Yes_no.On_yes | Yes_no.Not_shown) | None -> ());
    press ~cooldown_ms:dialog_cooldown_ms Wire.A)
  else press ~cooldown_ms:dialog_cooldown_ms Wire.B

let make ?(terastallize = false) ?(terastallize_every_turn = false)
    ?(confirm_intro = false) ?(double = false) ?(turn = Double_turn.create ())
    ?(end_on_dialog = false) ?(wild = false) ~picture ~log () :
    unit B.game_steps =
  let seen_battle = ref false in
  let terastallized = ref false in
  {
    next_event = next_event ~seen_battle ~confirm_intro ~end_on_dialog ~wild;
    use_move =
      use_move ~log ~double ~turn ~terastallize ~terastallize_every_turn
        ~terastallized;
    switch_to = (fun ~slot:_ -> false);
    send_in = Battle_send_in.send_in ~log ~double;
    run = (fun () -> ());
    use_item = Battle_bag_use.use_item ~log;
    level_up = Live_battle_level_up.game_steps ~picture ~log;
    answer_use_next;
    active_hp_low;
    choose_slots = (fun () -> None);
  }
