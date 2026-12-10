open Frlg_readers
module M = Menu_input

let use_row = 0

let closed_without ~log ~stone () =
  M.close_through_fades "the bag" Bag_screen.bag_open;
  M.settle_back ~label:("no " ^ stone) ~log

let open_bag ~log ~stone =
  match Menu_step.result (fun () -> Bag_items.open_to_item stone) with
  | Ok () -> Ok true
  | Error { Pokemon_engine.Failure.code = "not_in_bag"; _ } ->
      Result.map
        (fun () -> false)
        (Menu_step.result (closed_without ~log ~stone))
  | Error c -> Error c

let use_on ~stone ~slot =
  Menu_step.result (fun () ->
      Bag_items.use_selected stone use_row;
      Rare_candy_steps.choose_party_slot ~slot ())

let close_bag ~log () =
  Menu_step.result (fun () ->
      M.close_through_fades "the bag" Bag_screen.bag_open;
      M.settle_back ~label:"evolution stone" ~log)

let make ~log : Evolution_stone.game_steps =
  {
    open_bag = open_bag ~log;
    use_on;
    level_up = Rare_candy_steps.party_menu_game_steps ~log ();
    close_bag = close_bag ~log;
    log;
  }
