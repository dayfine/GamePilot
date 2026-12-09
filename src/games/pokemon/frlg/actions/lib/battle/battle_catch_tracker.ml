module Hud = Frlg_readers.Battle_hud
module CS = Pokemon_catch.Catch_state
module CR = Pokemon_catch.Catch_runner

type revive_item = { row : int; name : string; held : int }

type t = {
  mutable subscribed : bool;
  mutable active_slot : int;
  party_order : int array;
  mutable turns : int;
  mutable balls_thrown : int;
  mutable last_action_was_throw : bool;
  mutable pending_event : CR.event option;
  mutable revives_held : int;
  revive : revive_item option;
  catch_end : balls_thrown:int -> CR.event;
}

let battle_index tr logical_slot =
  Array.find_index (( = ) logical_slot) tr.party_order

let swap_into_lead tr idx =
  let cur = tr.party_order.(0) in
  tr.party_order.(0) <- tr.party_order.(idx);
  tr.party_order.(idx) <- cur

let make ~initial_active_slot ~revive ~catch_end =
  let tr =
    {
      subscribed = false;
      active_slot = initial_active_slot;
      party_order = [| 1; 2; 3; 4; 5; 6 |];
      turns = 0;
      balls_thrown = 0;
      last_action_was_throw = false;
      pending_event = None;
      revives_held =
        Option.fold ~none:0 ~some:(fun (r : revive_item) -> r.held) revive;
      revive;
      catch_end;
    }
  in
  Option.iter
    (fun idx -> if idx > 0 then swap_into_lead tr idx)
    (battle_index tr initial_active_slot);
  tr

let map_foe_status : Hud.foe_status -> CS.foe_status = function
  | Hud.Healthy -> CS.Healthy
  | Hud.Asleep -> CS.Asleep
  | Hud.Paralyzed -> CS.Paralyzed
  | Hud.Other_status -> CS.Other_status

let observed tr m : CS.t =
  let state =
    CS.observed ~turn:tr.turns ~active_slot:tr.active_slot
      ~active_hp_ratio:(Option.bind m Hud.player_hp_ratio)
      ~foe_hp_ratio:(Option.bind m Hud.foe_hp_ratio)
      ~foe_status:(Option.map map_foe_status (Option.bind m Hud.foe_status))
      ~balls_thrown:tr.balls_thrown
  in
  match tr.revive with
  | Some r -> { state with medicines_left = [ (r.name, tr.revives_held) ] }
  | None -> state
