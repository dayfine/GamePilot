module B = Pokemon_battle.Battle
module BL = Frlg_battle.Battle_look
module BS = Frlg_battle.Battle_steps
module Hud = Frlg_readers.Battle_hud
module Bag = Frlg_readers.Bag_screen
module CS = Pokemon_catch.Catch_state
module CR = Pokemon_catch.Catch_runner
module Tr = Battle_catch_tracker

type bag_layout = {
  ball_row : int;
  heal_row : int option;
  revive : Tr.revive_item option;
}

type config = {
  initial_active_slot : int;
  bag : bag_layout;
  event_timeout_ms : int;
}

type phase1_slots = {
  sleeper_slot : int;
  spore_move : int;
  swiper_slot : int;
  false_swipe_move : int;
  wall_slot : int option;
  send_in_order : int list;
}

type phase2_slots = {
  catcher_slot : int;
  spore_move : int;
  false_swipe_move : int;
  send_in_order : int list;
}

let default_ball_name = "ultra-ball"
let default_max_balls = 60
let default_max_turns = 80
let default_hp_floor = 0.35
let default_foe_hp_target = 0.15
let default_foe_hp_rechip = 0.25
let default_event_timeout_ms = 30_000

let default_config : config =
  {
    initial_active_slot = 1;
    bag = { ball_row = 0; heal_row = None; revive = None };
    event_timeout_ms = default_event_timeout_ms;
  }

let default_phase1_slots : phase1_slots =
  {
    sleeper_slot = 1;
    spore_move = 1;
    swiper_slot = 2;
    false_swipe_move = 1;
    wall_slot = None;
    send_in_order = [ 1; 2; 3; 4; 5 ];
  }

let default_phase2_slots : phase2_slots =
  {
    catcher_slot = 1;
    spore_move = 1;
    false_swipe_move = 2;
    send_in_order = [ 1; 2; 3; 4 ];
  }

let ensure_probes (tr : Tr.t) =
  if not tr.subscribed then (
    ignore (Effects.subscribe (BL.probes @ Hud.probes) : string list);
    tr.subscribed <- true)

let rec next_live_event ~log (battle : _ B.game_steps) cfg (tr : Tr.t) =
  ensure_probes tr;
  match battle.next_event ~timeout_ms:cfg.event_timeout_ms with
  | B.Action_menu ->
      tr.last_action_was_throw <- false;
      Ok (CR.Action_menu (Tr.observed tr (Effects.read ())))
  | B.Use_next ->
      log "FRLG catch: answering YES to 'Use next POKéMON?'";
      battle.answer_use_next true;
      next_live_event ~log battle cfg tr
  | B.Switch_in -> Ok (CR.Forced_switch { fainted_slot = tr.active_slot })
  (* A catch only on the nickname question held (Battle_catch_end). *)
  | (B.Battle_over | B.Move_learn) when tr.last_action_was_throw ->
      Ok (tr.catch_end ~balls_thrown:tr.balls_thrown)
  | B.Battle_over -> Ok CR.Foe_ended
  | (B.Timed_out | B.Stalled _) as ev ->
      Ok (CR.Unexpected (B.event_name ev ^ " waiting for FRLG battle event"))
  | (B.Level_up | B.Move_learn | B.Evolution | B.Switch_offer) as ev ->
      Ok (CR.Unexpected ("unexpected battle prompt: " ^ B.event_name ev))

let next_event ~log battle cfg (tr : Tr.t) () =
  match tr.pending_event with
  | Some ev ->
      tr.pending_event <- None;
      Ok ev
  | None -> next_live_event ~log battle cfg tr

let execute_move ~log (battle : _ B.game_steps) (tr : Tr.t) move_slot =
  log (Printf.sprintf "FRLG catch: Fight -> move %d" move_slot);
  tr.last_action_was_throw <- false;
  match
    battle.use_move ~slot:(move_slot - 1) ~target:B.Default ~expect:None
  with
  | B.Chosen ->
      tr.turns <- tr.turns + 1;
      Ok CR.Done
  (* 0 PP or Disable: back on the action menu, the policy chooses again. *)
  | B.Refused -> Ok CR.Move_refused
  | B.Other_move name -> Error ("unexpected move in slot: " ^ name)
  | B.Not_done reason -> Error reason

let switch_party ~log ~label ~count_turn act (tr : Tr.t) slot =
  match Tr.battle_index tr slot with
  | None -> Error (Printf.sprintf "unknown party slot %d" slot)
  | Some idx ->
      log
        (Printf.sprintf "FRLG catch: %s -> slot %d (pos %d)" label slot (idx + 1));
      tr.last_action_was_throw <- false;
      if act ~slot:idx then (
        Tr.swap_into_lead tr idx;
        tr.active_slot <- slot;
        if count_turn then tr.turns <- tr.turns + 1;
        Ok ())
      else Error (Printf.sprintf "could not %s party slot %d" label slot)

let execute_switch ~log (battle : _ B.game_steps) (tr : Tr.t) slot =
  switch_party ~log ~label:"Pokémon" ~count_turn:true battle.switch_to tr slot

let execute_throw ~log (battle : _ B.game_steps) cfg (tr : Tr.t) name =
  log ("FRLG catch: Bag -> throw " ^ name);
  let item : _ B.item =
    { pocket = Bag.Poke_balls; row = cfg.bag.ball_row; on_slot = None }
  in
  if battle.use_item item then (
    tr.balls_thrown <- tr.balls_thrown + 1;
    tr.turns <- tr.turns + 1;
    tr.last_action_was_throw <- true;
    Ok ())
  else (
    tr.last_action_was_throw <- false;
    tr.pending_event <- Some CR.No_balls;
    Ok ())

let heal_from_row ~log (battle : _ B.game_steps) (tr : Tr.t) row =
  log (Printf.sprintf "FRLG catch: Bag -> heal slot %d" tr.active_slot);
  tr.last_action_was_throw <- false;
  let item : _ B.item = { pocket = Bag.Items; row; on_slot = Some 0 } in
  if battle.use_item item then (
    tr.turns <- tr.turns + 1;
    Ok ())
  else Error (Printf.sprintf "could not heal party slot %d" tr.active_slot)

let execute_heal ~log battle cfg (tr : Tr.t) =
  match cfg.bag.heal_row with
  | Some row -> heal_from_row ~log battle tr row
  | None -> Error "no heal item configured (heal_row): nothing pressed"

(* The revived member stays where it is in the battle's party list. *)
let execute_revive ~log (battle : _ B.game_steps) (tr : Tr.t) slot =
  match (tr.revive, Tr.battle_index tr slot) with
  | None, _ -> Error "no revive item configured (bag.revive): nothing pressed"
  | Some _, None -> Error (Printf.sprintf "unknown party slot %d" slot)
  | Some r, Some idx ->
      log
        (Printf.sprintf "FRLG catch: Bag -> %s on slot %d (pos %d)" r.name slot
           (idx + 1));
      tr.last_action_was_throw <- false;
      let item : _ B.item =
        { pocket = Bag.Items; row = r.row; on_slot = Some idx }
      in
      if battle.use_item item then (
        tr.revives_held <- tr.revives_held - 1;
        tr.turns <- tr.turns + 1;
        Ok ())
      else Error (Printf.sprintf "could not revive party slot %d" slot)

let done_ = Result.map (fun () -> CR.Done)

let execute_command ~log battle cfg (tr : Tr.t) = function
  | CS.Use_move move_slot -> execute_move ~log battle tr move_slot
  | CS.Switch_to slot -> done_ (execute_switch ~log battle tr slot)
  | CS.Throw_ball name -> done_ (execute_throw ~log battle cfg tr name)
  | CS.Heal_active | CS.Use_medicine _ ->
      done_ (execute_heal ~log battle cfg tr)
  | CS.Revive { slot; _ } -> done_ (execute_revive ~log battle tr slot)
  | CS.Pause_for_user _ -> Ok CR.Done

let send_in ~log (battle : _ B.game_steps) (tr : Tr.t) slot =
  switch_party ~log ~label:"forced switch" ~count_turn:false battle.send_in tr
    slot

let make ?battle ?catch_end ?(log = ignore) cfg : CR.game_steps =
  let battle = Option.value ~default:(BS.make ~log ()) battle in
  let catch_end =
    Option.value ~default:(Battle_catch_end.on_console ~log) catch_end
  in
  let tr =
    Tr.make ~initial_active_slot:cfg.initial_active_slot ~revive:cfg.bag.revive
      ~catch_end
  in
  {
    next_event = next_event ~log battle cfg tr;
    execute = execute_command ~log battle cfg tr;
    send_in = send_in ~log battle tr;
  }

let build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot ~spore_move
    ~swiper_slot ~false_swipe_move ~wall ~send_in_order : CS.policy =
  let hp_floor = default_hp_floor in
  {
    status_setter =
      Some { slot = sleeper_slot; move_slot = spore_move; hp_floor };
    setup = None;
    heavy_chipper = None;
    false_swiper =
      Some
        {
          slot = swiper_slot;
          move_slot = false_swipe_move;
          require_status = true;
          hp_floor;
        };
    wall;
    ball_name;
    fallback_ball = None;
    max_balls;
    foe_hp_target = default_foe_hp_target;
    foe_hp_rechip = default_foe_hp_rechip;
    reapply_status = true;
    fallback_status_setter = None;
    status_tries = None;
    max_turns;
    send_in_order;
    heal_item = false;
    medicines = [];
    heal_reserve = None;
    lasting_status_move = None;
    revives = [];
  }

let phase1_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns)
    (s : phase1_slots) : CS.policy =
  let wall =
    Option.map
      (fun slot : CS.wall_config ->
        { slot; heal_move_slot = None; hp_floor = default_hp_floor })
      s.wall_slot
  in
  build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot:s.sleeper_slot
    ~spore_move:s.spore_move ~swiper_slot:s.swiper_slot
    ~false_swipe_move:s.false_swipe_move ~wall ~send_in_order:s.send_in_order

let phase2_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns)
    (slots : phase2_slots) : CS.policy =
  build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot:slots.catcher_slot
    ~spore_move:slots.spore_move ~swiper_slot:slots.catcher_slot
    ~false_swipe_move:slots.false_swipe_move ~wall:None
    ~send_in_order:slots.send_in_order

(* Spore from slot 1, move 1, then balls: no False Swipe, no HP target. *)
let spore_ball_policy ?(ball_name = default_ball_name)
    ?(max_balls = default_max_balls) ?(max_turns = default_max_turns) () :
    CS.policy =
  {
    (build_policy ~ball_name ~max_balls ~max_turns ~sleeper_slot:1 ~spore_move:1
       ~swiper_slot:1 ~false_swipe_move:1 ~wall:None
       ~send_in_order:default_phase1_slots.send_in_order)
    with
    false_swiper = None;
    foe_hp_target = 1.0;
    foe_hp_rechip = 1.0;
  }
