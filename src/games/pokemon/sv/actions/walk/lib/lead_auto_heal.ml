module Input = Sv_actions.Story_input

type game_steps = {
  menu : Overworld_menu.game_steps;
  move_to_lead_card : unit -> (unit, string) result;
  read_lead_fainted : unit -> bool option;
}

(* The fork's loop: X on the overworld; on the main menu the cursor to the
   lead's card, then Minus; B through dialog and out of the menu; done on the
   overworld; 5 minutes at most, 60 s at most with none of the three read. Its
   presses: X and Minus 160 ms then 1840 ms, B 160 ms then 840 ms. Where it
   differs: the fork takes any dialog as the heal's; here only Minus counts,
   so a stray dialog before it cannot skip the heal. The menu is looked for
   before dialog and the overworld (the fork watches the three at once). *)
let slow_press : Input.press_timing = { hold = 160; release = 1840 }
let limit_ms = 300_000
let no_screen_ms = 60_000

(* [Unhealed]: Minus not pressed yet; [Healed]: pressed, the lead's card not
   read since; [Checked]: read and standing, the way back to the overworld. *)
type stage = Unhealed | Healed | Checked

let fail_heal (m : Overworld_menu.game_steps) message =
  Error (m.failed "auto_heal_failed" ("the lead's Auto Heal: " ^ message))

let lead_still_fainted (m : Overworld_menu.game_steps) =
  Error
    (m.failed "lead_fainted"
       "the lead fainted in a wild battle and Auto Heal did not revive it (no \
        Revive in the Bag?); riding on would open the next battle with a \
        weaker Pokémon.")

let heal_on_menu steps =
  match steps.move_to_lead_card () with
  | Error e -> fail_heal steps.menu e
  | Ok () ->
      Input.press_with slow_press steps.menu.submit Wire.Minus;
      Ok Healed

let leave_menu steps line =
  steps.menu.log line;
  Input.press steps.menu.submit Wire.B;
  Ok Checked

let check_lead steps =
  match steps.read_lead_fainted () with
  | Some true -> lead_still_fainted steps.menu
  | Some false -> leave_menu steps "the lead's card shows HP after Auto Heal."
  | None ->
      leave_menu steps
        "the lead's HP bar was not read after Auto Heal; going on."

let on_menu steps = function
  | Unhealed -> heal_on_menu steps
  | Healed -> check_lead steps
  | Checked ->
      Input.press steps.menu.submit Wire.B;
      Ok Checked

let rec go steps ~deadline ~seen_at stage =
  let m = steps.menu in
  let s = m.read_screen () in
  let now = m.now () in
  if now >= deadline then fail_heal m "not done in 5 minutes."
  else if s.menu_open then step steps ~deadline (on_menu steps stage)
  else if s.dialog <> No_dialog then (
    Input.press m.submit Wire.B;
    go steps ~deadline ~seen_at:(m.now ()) stage)
  else if s.overworld && stage = Checked then Ok ()
  else if s.overworld then (
    Input.press_with slow_press m.submit Wire.X;
    go steps ~deadline ~seen_at:(m.now ()) stage)
  else if now -. seen_at >= float_of_int no_screen_ms then
    fail_heal m "no overworld, main menu or dialog read in 60 s."
  else (
    Input.wait m.submit Input.poll_ms;
    go steps ~deadline ~seen_at stage)

and step steps ~deadline = function
  | Error _ as e -> e
  | Ok stage -> go steps ~deadline ~seen_at:(steps.menu.now ()) stage

let run steps =
  steps.menu.log "Auto Healing the lead from the main menu.";
  let now = steps.menu.now () in
  go steps ~deadline:(now +. float_of_int limit_ms) ~seen_at:now Unhealed

(* Riding on with a fainted lead, the next wild battle opens with a weaker
   member whose first move may not hurt (Kirlia's Growl). *)
let after_flee steps = function
  | Wild_flee.Fled -> Ok ()
  | Fled_fainted -> run steps

(* As Party_lead opens the menu: 3 s for a screen's reader, 1 s per press. *)
let menu_open_ms = 3_000
let menu_cooldown_ms = 1_000

let live_move_to_lead_card () =
  Sv_actions.Main_menu_cursor.to_lead_card ~open_ms:menu_open_ms
    ~cooldown_ms:menu_cooldown_ms

let live_read_lead_fainted () =
  Option.bind (Switch.Fresh_frame.read ()) (fun m ->
      Sv_readers.Main_menu.party_fainted m 0)
