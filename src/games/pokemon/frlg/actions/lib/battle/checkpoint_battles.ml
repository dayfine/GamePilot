open Checkpoint_state
open Frlg_readers

let known_moves_count = 4
let heal_hp_threshold = 0.55
let heal_items = [ "full-restore"; "hyper-potion"; "super-potion"; "potion" ]
let sleep_items = [ "full-restore"; "full-heal"; "awakening" ]
let par_items = [ "full-restore"; "full-heal"; "parlyz-heal" ]

let medicines =
  List.sort_uniq String.compare (heal_items @ sleep_items @ par_items)

let bag_open_timeout_ms = 4000

let read_forget_list () : Pokemon_battle.Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init known_moves_count Summary_moves.read_row;
  }

type cure_memory = {
  mutable no_sleep : bool;
  mutable no_par : bool;
  bag : Heal_item_search.memory;
}

let fresh_cure_memory () =
  { no_sleep = false; no_par = false; bag = Heal_item_search.fresh_memory () }

let player_status_now () =
  Option.bind (Effects.read ()) Battle_hud.player_status

let status_needs_cure mem = function
  | Some Battle_hud.Asleep -> not mem.no_sleep
  | Some Paralyzed -> not mem.no_par
  | Some (Healthy | Other_status) | None -> false

let cure_items_for mem =
  let hp_low =
    match Option.bind (Effects.read ()) Battle_hud.player_hp_ratio with
    | Some r -> r < heal_hp_threshold
    | None -> false
  in
  let status = player_status_now () in
  let status_items =
    match status with
    | Some Asleep when not mem.no_sleep -> sleep_items
    | Some Paralyzed when not mem.no_par -> par_items
    | Some (Asleep | Paralyzed | Healthy | Other_status) | None -> []
  in
  if hp_low then
    match status with
    | Some Paralyzed -> heal_items @ status_items
    | _ -> status_items @ heal_items
  else status_items

let hp_heal_allowed ~log history r =
  let view = Heal_policy.Hit_history.view !history ~rule:0 ~hp:r ~max_hp:1.0 in
  match Heal_policy.Heal_guard.decide view with
  | Heal _ -> true
  | Attack reason ->
      log ("Battle heal skipped: " ^ reason ^ ".");
      false

let active_hp_low ~log history mem () =
  let hp = Option.bind (Effects.read ()) Battle_hud.player_hp_ratio in
  history := Heal_policy.Hit_history.menu !history ~hp;
  let hp_low =
    match hp with
    | Some r when r < heal_hp_threshold -> hp_heal_allowed ~log history r
    | Some _ | None -> false
  in
  hp_low || status_needs_cure mem (player_status_now ())

let tap_hold_ms = 100
let tap_gap_ms = 150
let heal_press_gap_ms = 500
let heal_bar_wait_ms = 1500
let heal_party_settle_ms = 300
let battle_return_poll_ms = 1500
let battle_return_max_a = 5
let tap_button b = Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:tap_gap_ms [ b ]
let tap_all buttons = ignore (Effects.submit (List.map tap_button buttons))

let select_heal_slug slug =
  Menu_input.run (fun () ->
      if Option.is_none (Bag_items.row_at_cursor slug) then (
        Bag_items.to_top ();
        Bag_items.select slug))

let try_select_heal items =
  List.find_opt (fun slug -> Result.is_ok (select_heal_slug slug)) items

let in_items read = Result.value (Menu_step.result read) ~default:None

let heal_search_steps : Heal_item_search.game_steps =
  {
    at_cursor =
      (fun slug ->
        Option.is_some (in_items (fun () -> Bag_items.row_at_cursor slug)));
    read_held =
      (fun slugs ->
        in_items (fun () ->
            Bag_items.to_top ();
            Bag_items.held_in_items slugs));
    select = (fun slug -> Result.is_ok (select_heal_slug slug));
  }

let wait_for_battle_return ~hold_ms ~cooldown_ms =
  let rec loop tries =
    match
      Effects.await ~timeout_ms:battle_return_poll_ms Battle_screen.hp_box
    with
    | Effects.Holds _ -> true
    | Effects.Timeout when tries <= 0 -> false
    | Effects.Timeout ->
        ignore (Effects.submit [ Wire.press ~hold_ms ~cooldown_ms [ Wire.A ] ]);
        loop (tries - 1)
  in
  loop battle_return_max_a

let party_heal_cmds =
  [
    Wire.Wait { wait_ms = heal_party_settle_ms };
    Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:heal_bar_wait_ms [ Wire.A ];
    Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:heal_press_gap_ms [ Wire.A ];
  ]

let finish_heal_on_party () =
  ignore (Effects.submit party_heal_cmds);
  wait_for_battle_return ~hold_ms:tap_hold_ms ~cooldown_ms:heal_press_gap_ms

let apply_selected_heal ~log slug =
  log ("Battle heal: using " ^ slug ^ ".");
  (* In battle the item menu has only USE / CANCEL; wait 500 ms after the
     first A so the second A is not dropped, then pick slot 0 on the party,
     wait for the HP bar to fill and dismiss the restored-HP/status text. *)
  let confirm =
    Wire.press ~hold_ms:tap_hold_ms ~cooldown_ms:heal_press_gap_ms [ Wire.A ]
  in
  ignore (Effects.submit [ confirm; confirm ]);
  match Effects.await ~timeout_ms:bag_open_timeout_ms Party_menu.party_menu with
  | Effects.Timeout -> false
  | Holds _ -> finish_heal_on_party ()

let x_item_hold_ms = 160
let x_item_open_ms = 800
let x_item_use_ms = 1500

let apply_selected_x_item ~log slug =
  log ("Battle setup: using " ^ slug ^ ".");
  ignore
    (Effects.submit
       [
         Wire.press ~hold_ms:x_item_hold_ms ~cooldown_ms:x_item_open_ms
           [ Wire.A ];
         Wire.press ~hold_ms:x_item_hold_ms ~cooldown_ms:x_item_use_ms
           [ Wire.A ];
       ]);
  wait_for_battle_return ~hold_ms:x_item_hold_ms ~cooldown_ms:x_item_open_ms

let close_battle_bag () =
  Menu_input.run (fun () ->
      Menu_input.close_through_fades "the bag" Bag_screen.bag_open)

let pick_bag_item ~log ~needs_party slugs =
  match try_select_heal slugs with
  | None -> Result.map (fun () -> None) (close_battle_bag ())
  | Some slug ->
      let ok =
        if needs_party then apply_selected_heal ~log slug
        else apply_selected_x_item ~log slug
      in
      Ok (if ok then Some slug else None)

let bag_settle_ms = 300

let open_battle_bag () =
  tap_all Frlg_battle.Battle_cursor.bag;
  match Effects.await ~timeout_ms:bag_open_timeout_ms Bag_screen.bag_open with
  | Effects.Timeout -> false
  | Holds _ ->
      (* Bag_screen.bag_open can hold on the last frames of the fade-in; wait
         for input to unlock so a zero-scroll item confirm is not eaten. *)
      ignore (Effects.submit [ Wire.Wait { wait_ms = bag_settle_ms } ]);
      true

let use_bag_item ~log ~needs_party slugs =
  if not (open_battle_bag ()) then Ok None
  else
    match Menu_input.run (fun () -> Bag_items.turn_to Items) with
    | Error _ -> Result.map (fun () -> None) (close_battle_bag ())
    | Ok () -> pick_bag_item ~log ~needs_party slugs

let read_active_foe ~log foes =
  let candidates =
    List.sort_uniq String.compare (List.map String.uppercase_ascii foes)
  in
  match
    Frlg_text.Line_reading.read ~ink:Frlg_text.Line_reading.ink
      (Text_data.small_glyphs ())
      Frlg_text.Text_lines.battle_foe_name candidates
  with
  | Ok (Frlg_text.Line_reading.Read { text; _ }) ->
      let slug = String.lowercase_ascii text in
      log ("Battle: foe " ^ slug ^ " is out.");
      Some slug
  | Ok (Frlg_text.Line_reading.No_match _) | Error _ -> None

let record_missing_status_cure mem = function
  | Some Battle_hud.Asleep -> mem.no_sleep <- true
  | Some Paralyzed -> mem.no_par <- true
  | Some (Healthy | Other_status) | None -> ()

let close_heal_bag ~log () =
  Result.iter_error
    (fun c -> log ("Battle heal: " ^ Pokemon_engine.Failure.cause_to_string c))
    (close_battle_bag ())

let choose_and_use_heal ~log mem status items =
  match Heal_item_search.choose heal_search_steps mem.bag ~medicines items with
  | None ->
      record_missing_status_cure mem status;
      close_heal_bag ~log ();
      false
  | Some slug -> apply_selected_heal ~log slug

let pick_and_use_heal ~log mem status items =
  match Menu_input.run (fun () -> Bag_items.turn_to Items) with
  | Error _ ->
      close_heal_bag ~log ();
      false
  | Ok () -> choose_and_use_heal ~log mem status items

let use_battle_heal ~log mem
    (item : Bag_screen.pocket Pokemon_battle.Battle.item) =
  if item.row >= 0 then false
  else
    let status = player_status_now () in
    match Heal_item_search.candidates mem.bag (cure_items_for mem) with
    | [] ->
        record_missing_status_cure mem status;
        false
    | items -> open_battle_bag () && pick_and_use_heal ~log mem status items

let battle_game_steps ~log ?on_frame () =
  let history = ref Heal_policy.Hit_history.start in
  let mem = fresh_cure_memory () in
  let level_up =
    Battle_level_up_steps.make ~read_forget_list
      ~is_switch_offer:Switch_offer.read ~log ()
  in
  let base =
    Frlg_battle.Battle_steps.make ~log ?on_frame ~level_up
      ~is_switch_offer:Switch_offer.read
      ~active_hp_low:(active_hp_low ~log history mem)
      ()
  in
  let use_item (item : Bag_screen.pocket Pokemon_battle.Battle.item) =
    let used =
      if item.row < 0 then use_battle_heal ~log mem item else base.use_item item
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

let battle_on ?on_frame t wrap script =
  let probes = Frlg_battle.Battle_look.probes @ Battle_hud.probes in
  Effects.with_probes probes (fun () ->
      Pokemon_battle.Scripted_battle.run ~log:t.config.log
        (wrap (battle_game_steps ~log:t.config.log ?on_frame ()))
        script)

let battle t script = battle_on t Fun.id script

let find_battle t ~pace ~patch () =
  Paced_battle.find ~log:t.config.log ~pace ~patch
    ~stands:(fun at -> t.at <- Some at)
    (Paced_battle.reckoned t.at)

let known_moves t ~slot = Summary_moves.read_known ~log:t.config.log ~slot
let species_at t slot = List.nth_opt (Party_roster.to_list !(t.party)) (slot - 1)
