(* Prints the [subscribe] params of a set of FRLG reader probes, for the
   daemon's offline [probe_images] tool: the screen facts' by default, the
   menu readers' with the argument [menus], the battle prompts' with
   [battle], the PC's with [pc], the Trainer Card's with [card], the ACE
   setup's (Easy Chat, box screen, the PC screens) with [ace], the Pokédex's
   with [dex], the naming screen's (and the box title menu's) with
   [naming], the battle HUD's (HP bars, the foe's status badge) with
   [status], Surf's mount under the player with [surf], what the battle
   steps' classifier (Frlg_battle.Battle_look) reads with [battle_look], the
   party menu's text looks with [party_menu_text], a box's slots with
   [occupancy], the Four Island Day Care man with [daycare_man], a Center's 2F column with
   [upstairs_column], the Cable Club and Trade Center screens with
   [link_trade], the Move Maniac's screens with [relearner]. Boxes are relative to the game
   picture, so one spec serves every backend; [probe_images --viewport] says
   where the picture sits in the images. regen_fixtures.sh makes the fixtures
   with it. *)

open Frlg_readers

let menu_probes =
  Start_menu.probes @ Bag_screen.probes @ Party_menu.probes
  @ Summary_screen.probes @ Money_box.probes @ Move_list_cursor.probes
  @ Member_menu.probes @ Berry_pouch_screen.probes @ Mail_editor.probes
  @ Party_dialogs.probes @ Shiny_star.probes
  @ Script_menu.probes Script_menu.seagallop_islands
  @ Script_menu.probes Script_menu.seagallop_vermilion
  @ Script_menu.probes Script_menu.seagallop_navel_birth
  @ Script_menu.probes Script_menu.seagallop_navel
  @ Script_menu.probes Script_menu.seagallop_birth
  @ Script_menu.probes Script_menu.seagallop_return
  @ Script_menu.probes Script_menu.seagallop_destinations
  @ Script_menu.probes Script_menu.seagallop_more_destinations

let battle_probes =
  Battle_screen.probes @ Battle_yes_no.probes @ Battle_text_arrow.probes
  @ Move_pp.probes @ Dark_corners.probes @ Caught_mark.probes

(* What Frlg_battle.Battle_look reads (its [probes]), for its classifier's
   real frames. *)
let battle_look_probes =
  Battle_screen.probes @ Battle_yes_no.probes @ Battle_text_arrow.probes
  @ Move_pp.probes @ Dark_corners.probes @ Party_menu.probes @ Bag_screen.probes
  @ Summary_screen.probes @ Move_list_cursor.probes @ Dialog.probes

let () =
  let probes =
    match Sys.argv with
    | [| _; "menus" |] -> menu_probes
    | [| _; "battle" |] -> battle_probes
    | [| _; "battle_look" |] -> battle_look_probes
    | [| _; "status" |] -> Battle_screen.probes @ Battle_hud.probes
    | [| _; "route12" |] -> Route12_bridge.probes
    | [| _; "surf" |] -> Surf_blob.probes
    | [| _; "daycare_man" |] -> Daycare_man.probes
    | [| _; "upstairs_column" |] -> Upstairs_column.probes
    | [| _; "link_trade" |] ->
        Trade_center.probes @ Cable_club.probes @ Downstairs_column.probes
        @ Upstairs_column.probes
    | [| _; "relearner" |] ->
        Relearner_list.probes @ Summary_screen.probes @ Move_list_cursor.probes
    | [| _; "pc" |] -> Pc_screen.probes
    | [| _; "card" |] -> Trainer_card_front.probes
    | [| _; "ace" |] ->
        Easy_chat_screen.probes @ Pc_box_screen.probes @ Pc_screen.probes
    | [| _; "dex" |] -> Pokedex_list.probes @ Pokedex_area.probes
    | [| _; "naming" |] -> Naming_screen.probes @ Pc_box_screen.probes
    | [| _; "trigger" |] ->
        Pc_box_screen.probes @ Item_pc_screen.probes @ Pc_screen.probes
    | [| _; "withdraw_box" |] -> Pc_box_screen.probes @ Pc_screen.probes
    | [| _; "wallpaper" |] -> Box_wallpaper.probes
    | [| _; "occupancy" |] -> Pc_box_occupancy.probes
    | [| _; "party_health" |] -> Party_menu.probes @ Party_health.probes
    | [| _; "party_menu_text" |] -> Party_menu.probes @ Party_menu_text.probes
    | _ ->
        Screen_facts.probes @ Scene_signature.probes @ Dialog.yes_no_probes
        @ Load_menu.probes
  in
  let call = Wire.Subscribe probes in
  let request = Wire.json_of_message (Request { id = 1; call }) in
  print_endline
    (Yojson.Safe.pretty_to_string (Yojson.Safe.Util.member "params" request))
