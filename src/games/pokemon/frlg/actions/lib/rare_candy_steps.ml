open Frlg_readers
module M = Menu_input
module Level_up = Pokemon_battle.Level_up

let candy = "rare-candy"
let use_row = 0
let known_moves = 4
let next_timeout_ms = 20_000

let probes =
  Party_dialogs.probes @ Party_menu.probes @ Bag_screen.probes
  @ Level_up_screens.probes @ Dialog.probes

let still_ms = Level_up_steps.still_ms
let evolution_hold_ms = Level_up_steps.evolution_hold_ms

(* The bag back, its pocket's arrows shown, which the C++ does not read: the
   item-use animation before a level-up fades in through a dim frame where the
   bag's boxes pass by hue alone. *)
let in_bag m =
  Bag_screen.bag_open m
  && Bag_screen.pocket m <> None
  && not (Bag_screen.item_menu m)

let party_menu : Level_up_screens.context =
  {
    stats = Party_dialogs.level_up_box;
    question = Party_dialogs.move_learn_box;
    back = in_bag;
  }

let classify = Level_up_screens.classify party_menu
let arrow m = Dialog.advance_arrow m || Battle_text_arrow.advance_arrow m
let stray_item_menu m = Bag_screen.item_menu m

type party_choose_timing = { input_ms : int; press_ms : int; max_presses : int }

let party_choose = { input_ms = 500; press_ms = 600; max_presses = 5 }

(* On "Use on which POKéMON?" the blue CANCEL button covers the right edge of
   Dialog.dialog_up; once A is taken, the full-width white dialog box (or the
   stats/bag/evolution) appears. Waiting [party_choose.input_ms] and retrying A
   avoids an A dropped during the fade-in from Bag to Party. *)
let candy_taken m =
  Dialog.dialog_up m || classify m <> None || not (Party_menu.party_menu m)

let choose_party_slot ~slot () =
  ignore
    (M.await_screen ~code:"no_party" "the party to use it on"
       Party_menu.party_menu);
  ignore (Effects.submit [ Wire.Wait { wait_ms = party_choose.input_ms } ]);
  Menu_cursor.move_to ~code:"no_party" Menu_cursor.party slot;
  M.press_until ~max_presses:party_choose.max_presses ~code:"no_party"
    "the item used on the member" Wire.A ~cooldown_ms:party_choose.press_ms
    candy_taken

let closed_without_candy ~log () =
  M.close_through_fades "the bag" Bag_screen.bag_open;
  M.settle_back ~label:"no rare candy" ~log

let open_bag ~log () : (Rare_candy.opened, Pokemon_engine.Failure.cause) result
    =
  match Menu_step.result (fun () -> Bag_items.open_to_item candy) with
  | Ok () -> Ok Rare_candy.Opened
  | Error { Pokemon_engine.Failure.code = "not_in_bag"; _ } ->
      Result.map
        (fun () -> Rare_candy.No_candy)
        (Menu_step.result (closed_without_candy ~log))
  | Error c -> Ok (Not_opened (Pokemon_engine.Failure.cause_to_string c))

let use_candy ~slot : (Rare_candy.opened, Pokemon_engine.Failure.cause) result =
  match Menu_step.result (fun () -> Bag_items.use_selected candy use_row) with
  | Ok () ->
      Result.map
        (fun () -> Rare_candy.Opened)
        (Menu_step.result (choose_party_slot ~slot))
  | Error { Pokemon_engine.Failure.code = "not_in_bag"; _ } ->
      Ok Rare_candy.No_candy
  | Error c -> Ok (Not_opened (Pokemon_engine.Failure.cause_to_string c))

let read_list () : Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init known_moves Summary_moves.read_row;
  }

(* Through its fade: no B while the overworld's fade-in is still coming up. *)
let close_bag ~log () =
  Menu_step.result (fun () ->
      M.close_through_fades "the bag" Bag_screen.bag_open;
      M.settle_back ~label:"rare candy" ~log)

let party_press : Level_up_steps.press_timing =
  {
    button_hold_ms = M.button_hold_ms;
    button_cooldown_ms = M.page_press_ms;
    down_hold_ms = M.tap_hold_ms;
    down_cooldown_ms = M.tap_release_ms;
  }

let party_menu_game_steps ~log : Level_up.game_steps =
  Level_up_steps.make ~screens:party_menu ~press:party_press ~arrow
    ~still_text:Dialog.dialog_up ~next_timeout_ms ~stray_menu:stray_item_menu
    ~read_forget_list:read_list ~log ()

let make ~log : Rare_candy.game_steps =
  {
    open_bag = open_bag ~log;
    use_candy;
    level_up = party_menu_game_steps ~log;
    close_bag = close_bag ~log;
    log;
  }
