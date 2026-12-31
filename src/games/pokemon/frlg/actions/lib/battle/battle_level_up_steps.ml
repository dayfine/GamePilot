open Frlg_readers

let battle_press : Level_up_steps.press_timing =
  {
    button_hold_ms = 140;
    button_cooldown_ms = 260;
    down_hold_ms = 140;
    down_cooldown_ms = 260;
  }

(* Gym Leader and Champion defeat speeches after a battle-ending level-up can
   exceed 20 s of text pages before returning to the overworld. *)
let next_timeout_ms = 60_000

let battle_question m =
  Battle_yes_no.yes_no_box m && Battle_screen.battle_text_box m

let battle : Level_up_screens.context =
  {
    stats = Battle_screen.level_up_box;
    question = battle_question;
    back = (fun m -> Battle_screen.battle_menu m || Party_menu.party_menu m);
  }

let arrow m = Battle_text_arrow.advance_arrow m && not (Dialog.dialog_up m)

(* The white text box counts: {!Frlg_battle.Event_rule} presses it on once
   [Back]. *)
let is_no_battle m =
  match Frlg_battle.Battle_look.(classify (of_measurements m)) with
  | No_battle | White_box -> true
  | _ -> false

let make ?read_forget_list ?is_switch_offer ?log () :
    Pokemon_battle.Level_up.game_steps =
  Level_up_steps.make ~screens:battle ~press:battle_press ~arrow
    ~still_text:Battle_screen.battle_text_box ~next_timeout_ms
    ~stray_menu:Battle_screen.move_menu
    ~back_after:(is_no_battle, Frlg_battle.Event_rule.over_after_ms)
    ?is_switch_offer ?read_forget_list ?log ()
