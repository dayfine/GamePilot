open Checkpoint_state
open Frlg_readers

let known_moves_count = 4
let heal_hp_threshold = 0.55
let heal_items = [ "full-restore"; "hyper-potion"; "super-potion"; "potion" ]
let bag_open_timeout_ms = 4000

let read_forget_list () : Pokemon_battle.Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init known_moves_count Summary_moves.read_row;
  }

let active_hp_low ~log history () =
  let hp = Option.bind (Effects.read ()) Battle_hud.player_hp_ratio in
  history := Heal_policy.Hit_history.menu !history ~hp;
  match hp with
  | Some r when r < heal_hp_threshold -> (
      let view =
        Heal_policy.Hit_history.view !history ~rule:0 ~hp:r ~max_hp:1.0
      in
      match Heal_policy.Heal_guard.decide view with
      | Heal _ -> true
      | Attack reason ->
          log ("Battle heal skipped: " ^ reason ^ ".");
          false)
  | Some _ | None -> false

let tap_hold_ms = 100
let tap_gap_ms = 150
let heal_press_gap_ms = 500
let heal_bar_wait_ms = 1500
let heal_party_settle_ms = 300
let battle_return_timeout_ms = 10000
let tap_button b = Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:tap_gap_ms [ b ]
let tap_all buttons = ignore (Effects.submit (List.map tap_button buttons))

let select_heal_slug slug =
  Menu_input.run (fun () ->
      Bag_items.to_top ();
      Bag_items.select slug)

let try_select_heal () =
  List.find_opt (fun slug -> Result.is_ok (select_heal_slug slug)) heal_items

let battle_back_without_evolution m =
  Battle_screen.battle_shows m && not (Evolution_screen.evolution_shows m)

let finish_heal_on_party () =
  ignore
    (Effects.submit
       [
         Wire.Wait { wait_ms = heal_party_settle_ms };
         Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:heal_bar_wait_ms
           [ Wire.A ];
         Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:heal_press_gap_ms
           [ Wire.A ];
       ]);
  match
    Effects.await ~timeout_ms:battle_return_timeout_ms
      battle_back_without_evolution
  with
  | Effects.Holds _ -> true
  | Timeout -> false

let apply_selected_heal ~log slug =
  log ("Battle heal: using " ^ slug ^ ".");
  (* In battle the item menu has only USE / CANCEL; wait 500 ms after the
     first A so the second A is not dropped, then pick slot 0 on the party,
     wait for the HP bar to fill and dismiss the restored-HP text. *)
  let confirm =
    Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:heal_press_gap_ms [ Wire.A ]
  in
  ignore (Effects.submit [ confirm; confirm ]);
  match Effects.await ~timeout_ms:bag_open_timeout_ms Party_menu.party_menu with
  | Effects.Timeout -> false
  | Holds _ -> finish_heal_on_party ()

let pick_and_use_heal ~log () =
  match Menu_input.run (fun () -> Bag_items.pocket_top Items) with
  | Error _ ->
      Menu_input.close_through_fades "the bag" Bag_screen.bag_open;
      false
  | Ok () -> (
      match try_select_heal () with
      | None ->
          Menu_input.close_through_fades "the bag" Bag_screen.bag_open;
          false
      | Some slug -> apply_selected_heal ~log slug)

let use_battle_heal ~log (item : Bag_screen.pocket Pokemon_battle.Battle.item) =
  if item.row >= 0 then false
  else (
    tap_all Frlg_battle.Battle_cursor.bag;
    match Effects.await ~timeout_ms:bag_open_timeout_ms Bag_screen.bag_open with
    | Effects.Timeout -> false
    | Holds _ -> pick_and_use_heal ~log ())

let battle_game_steps ~log () =
  let history = ref Heal_policy.Hit_history.start in
  let base =
    Frlg_battle.Battle_steps.make ~log ~read_forget_list
      ~is_switch_offer:Switch_offer.read
      ~active_hp_low:(active_hp_low ~log history)
      ()
  in
  let use_item (item : Bag_screen.pocket Pokemon_battle.Battle.item) =
    let used =
      if item.row < 0 then use_battle_heal ~log item else base.use_item item
    in
    if used then history := Heal_policy.Hit_history.acted !history (Heal 0);
    used
  in
  let use_move ~slot ~target ~expect =
    let res = base.use_move ~slot ~target ~expect in
    (match res with
    | Chosen -> history := Heal_policy.Hit_history.acted !history Attack
    | Refused | Blocked | Other_move _ | Not_done _ -> ());
    res
  in
  let send_in ~slot =
    let ok = base.send_in ~slot in
    if ok then history := Heal_policy.Hit_history.lead_changed !history;
    ok
  in
  let switch_to ~slot =
    let ok = base.switch_to ~slot in
    if ok then history := Heal_policy.Hit_history.lead_changed !history;
    ok
  in
  { base with use_item; use_move; send_in; switch_to }

let battle_on t wrap script =
  let probes = Frlg_battle.Battle_look.probes @ Battle_hud.probes in
  Effects.with_probes probes (fun () ->
      Pokemon_battle.Scripted_battle.run ~log:t.config.log
        (wrap (battle_game_steps ~log:t.config.log ()))
        script)

let battle t script = battle_on t Fun.id script

let find_battle t ~pace ~patch () =
  Paced_battle.find ~log:t.config.log ~pace ~patch
    ~stands:(fun at -> t.at <- Some at)
    (Paced_battle.reckoned t.at)

let known_moves t ~slot = Summary_moves.read_known ~log:t.config.log ~slot
let species_at t slot = List.nth_opt (Party_roster.to_list !(t.party)) (slot - 1)
