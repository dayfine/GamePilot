module B = Pokemon_battle.Battle
module BL = Frlg_battle.Battle_look
module BS = Frlg_battle.Battle_steps
module Hud = Frlg_readers.Battle_hud
module Bag = Frlg_readers.Bag_screen
module CS = Pokemon_catch.Catch_state
module CR = Pokemon_catch.Catch_runner

type bag_layout = { ball_row : int }

type config = {
  initial_active_slot : int;
  bag : bag_layout;
  medicines : string list;
  event_timeout_ms : int;
}

let default_event_timeout_ms = 30_000

let default_config : config =
  {
    initial_active_slot = 1;
    bag = { ball_row = 0 };
    medicines = [];
    event_timeout_ms = default_event_timeout_ms;
  }

(* Each name once, where it is first listed: Full Restore may heal HP and
   cure a status both. *)
let first_of_each names =
  List.rev
    (List.fold_left
       (fun kept name -> if List.mem name kept then kept else name :: kept)
       [] names)

let config_for (policy : CS.policy) =
  let items = policy.medicines @ policy.status_cures @ policy.revives in
  { default_config with medicines = first_of_each items }

type tracker = {
  mutable subscribed : bool;
  mutable active_slot : int;
  (* Live battle order, index 0 active: a switch swaps it with the chosen one. *)
  party_order : int array;
  mutable turns : int;
  mutable balls_thrown : int;
  mutable last_action_was_throw : bool;
  (* RUN chosen and no action menu since: the battle's end is a getaway. *)
  mutable ran : bool;
  mutable pending_event : CR.event option;
  (* Each medicine's count as last read; [None] until the bag reads it. *)
  mutable medicine_counts : (string * int option) list;
  catch_end : balls_thrown:int -> CR.event;
  foe_flight : Foe_flight.t option;
}

let find_battle_index tr logical_slot =
  Array.find_index (( = ) logical_slot) tr.party_order

let swap_into_lead tr idx =
  let cur = tr.party_order.(0) in
  tr.party_order.(0) <- tr.party_order.(idx);
  tr.party_order.(idx) <- cur

let ensure_probes tr =
  if not tr.subscribed then (
    let flight = Option.fold ~none:[] ~some:Foe_flight.probes tr.foe_flight in
    ignore (Effects.subscribe (BL.probes @ Hud.probes @ flight) : string list);
    tr.subscribed <- true)

let map_foe_status : Hud.foe_status -> CS.foe_status = function
  | Hud.Healthy -> CS.Healthy
  | Hud.Asleep -> CS.Asleep
  | Hud.Paralyzed -> CS.Paralyzed
  | Hud.Other_status -> CS.Other_status

(* A count not read yet is taken as one held: the bag says at its use. *)
let medicines_left tr =
  List.filter_map
    (fun (name, count) ->
      match Option.value ~default:1 count with 0 -> None | n -> Some (name, n))
    tr.medicine_counts

let state_of_frame tr m : CS.t =
  let s =
    CS.observed ~turn:tr.turns ~active_slot:tr.active_slot
      ~active_hp_ratio:(Option.bind m Hud.player_hp_ratio)
      ~foe_hp_ratio:(Option.bind m Hud.foe_hp_ratio)
      ~foe_status:(Option.map map_foe_status (Option.bind m Hud.foe_status))
      ~balls_thrown:tr.balls_thrown
  in
  {
    s with
    medicines_left = medicines_left tr;
    active_status = Option.map map_foe_status (Option.bind m Hud.player_status);
  }

(* What the HUD read at the action menu, for the log: the policy statuses,
   chips and throws by it. *)
let status_name = function
  | None -> "unread"
  | Some CS.Healthy -> "healthy"
  | Some CS.Asleep -> "asleep"
  | Some CS.Paralyzed -> "paralyzed"
  | Some CS.Other_status -> "other status"

let describe_read (s : CS.t) =
  let hp =
    Option.fold ~none:"unread"
      ~some:(fun r -> Printf.sprintf "%.0f%%" (r *. 100.0))
      s.foe_hp_ratio
  in
  Printf.sprintf "FRLG catch: foe read HP %s, status %s; our status %s" hp
    (status_name s.foe_status)
    (status_name s.active_status)

let rec next_live_event ~log (battle : _ B.game_steps) cfg tr =
  ensure_probes tr;
  match battle.next_event ~timeout_ms:cfg.event_timeout_ms with
  | B.Action_menu ->
      tr.last_action_was_throw <- false;
      tr.ran <- false;
      let state = state_of_frame tr (Effects.read ()) in
      log (describe_read state);
      Ok (CR.Action_menu state)
  | B.Use_next ->
      log "FRLG catch: answering YES to 'Use next POKéMON?'";
      battle.answer_use_next true;
      next_live_event ~log battle cfg tr
  | B.Switch_in -> Ok (CR.Forced_switch { fainted_slot = tr.active_slot })
  (* A catch only on the nickname question held (Battle_catch_end). *)
  | (B.Battle_over | B.Move_learn) when tr.last_action_was_throw ->
      Ok (tr.catch_end ~balls_thrown:tr.balls_thrown)
  | B.Battle_over when tr.ran -> Ok CR.Got_away
  | B.Battle_over -> Ok CR.Foe_ended
  | (B.Timed_out | B.Stalled _) as ev ->
      Ok (CR.Unexpected (B.event_name ev ^ " waiting for FRLG battle event"))
  | (B.Level_up | B.Move_learn | B.Evolution | B.Switch_offer) as ev ->
      Ok (CR.Unexpected ("unexpected battle prompt: " ^ B.event_name ev))

let next_event ~log battle cfg tr () =
  match tr.pending_event with
  | Some ev ->
      tr.pending_event <- None;
      Ok ev
  | None -> next_live_event ~log battle cfg tr

let execute_move ~log (battle : _ B.game_steps) tr move_slot =
  log (Printf.sprintf "FRLG catch: Fight -> move %d" move_slot);
  tr.last_action_was_throw <- false;
  match
    battle.use_move ~slot:(move_slot - 1) ~target:B.Default ~expect:None
  with
  | B.Chosen ->
      tr.turns <- tr.turns + 1;
      Ok CR.Done
  (* 0 PP, or blocked by Taunt: back on the action menu, the policy chooses. *)
  | B.Refused -> Ok CR.Move_refused
  | B.Blocked -> Ok CR.Move_blocked
  | B.Other_move name -> Error ("unexpected move in slot: " ^ name)
  | B.Not_done reason -> Error reason

(* [Ok false]: the game did not send the member in. *)
let switch_party ~log ~label ~count_turn act tr slot =
  match find_battle_index tr slot with
  | None -> Error (Printf.sprintf "unknown party slot %d" slot)
  | Some idx ->
      log
        (Printf.sprintf "FRLG catch: %s -> slot %d (pos %d)" label slot (idx + 1));
      tr.last_action_was_throw <- false;
      if act ~slot:idx then (
        swap_into_lead tr idx;
        tr.active_slot <- slot;
        if count_turn then tr.turns <- tr.turns + 1;
        Ok true)
      else Ok false

(* A switch the game turned down ("has no energy left to battle!"):
   {!Frlg_battle.Battle_steps}' [switch_to] backs out to the action menu, and
   the policy chooses again without that member. *)
let execute_switch ~log (battle : _ B.game_steps) tr slot =
  Result.map
    (fun sent -> if sent then CR.Done else CR.Switch_refused)
    (switch_party ~log ~label:"Pokémon" ~count_turn:true battle.switch_to tr
       slot)

let execute_throw ~log (battle : _ B.game_steps) cfg tr name =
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

let set_count tr name count =
  tr.medicine_counts <-
    (name, count) :: List.remove_assoc name tr.medicine_counts

let medicine_used ~log tr name held =
  let left = Option.map (fun n -> max 0 (n - 1)) held in
  log
    (match left with
    | Some n -> Printf.sprintf "FRLG catch: %s used, %d left" name n
    | None -> Printf.sprintf "FRLG catch: %s used (its count did not read)" name);
  set_count tr name left;
  tr.turns <- tr.turns + 1

(* None held: back on the action menu with no turn used, the next medicine
   (or no heal) chosen there. *)
let medicine_outcome ~log tr name = function
  | Ok (Battle_medicine.Used { held }) ->
      medicine_used ~log tr name held;
      Ok CR.Done
  | Ok Battle_medicine.Not_held ->
      log ("FRLG catch: " ^ name ^ " ran out: none in the Items pocket");
      set_count tr name (Some 0);
      Ok CR.Not_held
  | Error cause -> Error (Pokemon_engine.Failure.cause_to_string cause)

let execute_medicine ~log use_medicine tr name =
  log (Printf.sprintf "FRLG catch: Bag -> %s on slot %d" name tr.active_slot);
  tr.last_action_was_throw <- false;
  medicine_outcome ~log tr name (use_medicine name)

(* An X item from the battle's Items pocket goes on the member on the field
   with no party list (Checkpoint_battles.use_bag_item, as setup battles use
   them); none held leaves the action menu with no turn used. *)
let execute_battle_item ~log tr name =
  log ("FRLG catch: Bag -> " ^ name);
  tr.last_action_was_throw <- false;
  match Checkpoint_battles.use_bag_item ~log ~needs_party:false [ name ] with
  | Some _ ->
      tr.turns <- tr.turns + 1;
      Ok CR.Done
  | None ->
      log ("FRLG catch: no " ^ name ^ " in the Items pocket");
      Ok CR.Not_held

(* A revive on the fainted member's row of the battle's party list, which is
   in battle order; the member stays off the field. *)
let execute_revive ~log use_revive tr ~item ~slot =
  match find_battle_index tr slot with
  | None -> Error (Printf.sprintf "unknown party slot %d" slot)
  | Some idx ->
      log
        (Printf.sprintf "FRLG catch: revive on slot %d (pos %d) with %s" slot
           (idx + 1) item);
      tr.last_action_was_throw <- false;
      medicine_outcome ~log tr item (use_revive ~row:(idx + 1) item)

(* RUN ({!Frlg_battle.Battle_steps}' [run], as the roamer search flees wild
   ones): "Got away safely!" ends the battle; a refusal brings the action
   menu back. *)
let execute_run ~log (battle : _ B.game_steps) tr =
  log "FRLG catch: RUN";
  tr.last_action_was_throw <- false;
  battle.run ();
  tr.ran <- true;
  tr.turns <- tr.turns + 1;
  Ok CR.Done

let done_ = Result.map (fun () -> CR.Done)

let execute_command ~log battle (use_medicine, use_revive) cfg tr = function
  | CS.Use_move move_slot -> execute_move ~log battle tr move_slot
  | CS.Switch_to slot -> execute_switch ~log battle tr slot
  | CS.Throw_ball name -> done_ (execute_throw ~log battle cfg tr name)
  | CS.Use_medicine name -> execute_medicine ~log use_medicine tr name
  | CS.Revive { item; slot } -> execute_revive ~log use_revive tr ~item ~slot
  | CS.Use_battle_item name -> execute_battle_item ~log tr name
  | CS.Heal_active -> Error "FRLG heals by name (medicines): nothing pressed"
  | CS.Run_away -> execute_run ~log battle tr
  | CS.Pause_for_user _ -> Ok CR.Done

let send_in ~log (battle : _ B.game_steps) tr slot =
  match
    switch_party ~log ~label:"forced switch" ~count_turn:false battle.send_in tr
      slot
  with
  | Ok true -> Ok ()
  | Ok false -> Error (Printf.sprintf "could not send in party slot %d" slot)
  | Error _ as e -> e

let make ?battle ?use_medicine ?use_revive ?catch_end ?foe_flight
    ?(log = ignore) cfg : CR.game_steps =
  let battle =
    match battle with
    | Some b -> b
    | None ->
        let on_frame = Option.map Foe_flight.see foe_flight in
        BS.make ?on_frame ~log ()
  in
  let use_medicine =
    Option.value ~default:(Battle_medicine.use_on_active ~log) use_medicine
  and use_revive =
    Option.value ~default:(Battle_medicine.use_on_row ~log) use_revive
  in
  let catch_end =
    Option.value ~default:(Battle_catch_end.on_console ~log) catch_end
  in
  let tr =
    {
      subscribed = false;
      active_slot = cfg.initial_active_slot;
      party_order = [| 1; 2; 3; 4; 5; 6 |];
      turns = 0;
      balls_thrown = 0;
      last_action_was_throw = false;
      ran = false;
      pending_event = None;
      medicine_counts = List.map (fun name -> (name, None)) cfg.medicines;
      catch_end;
      foe_flight;
    }
  in
  Option.iter
    (fun idx -> if idx > 0 then swap_into_lead tr idx)
    (find_battle_index tr cfg.initial_active_slot);
  {
    next_event = next_event ~log battle cfg tr;
    execute = execute_command ~log battle (use_medicine, use_revive) cfg tr;
    send_in = send_in ~log battle tr;
  }
