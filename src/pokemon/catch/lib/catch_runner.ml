type event =
  | Action_menu of Catch_state.t
  | Forced_switch of { fainted_slot : int }
  | Caught
  | No_balls
  | Foe_ended
  | Foe_fainted
  | Battle_lost
  | Got_away
  | Unexpected of string

type executed = Done | Move_refused | Move_blocked | Switch_refused | Not_held

type game_steps = {
  next_event : unit -> (event, string) result;
  execute : Catch_state.command -> (executed, string) result;
  send_in : int -> (unit, string) result;
}

type summary = { turns : int; balls_thrown : int; switches : int; heals : int }

type outcome =
  | Caught of summary
  | No_balls of summary
  | Foe_ended of summary
  | Foe_fainted of summary
  | Paused of { reason : string; summary : summary }
  | Failed of { reason : string; summary : summary }
  | Got_away of {
      summary : summary;
      foe_hp_ratio : float option;
      foe_status : Catch_state.foe_status option;
    }

let empty_summary = { turns = 0; balls_thrown = 0; switches = 0; heals = 0 }

type counters = {
  summary : summary;
  setup_uses : int;
  wall_move_heals : int;
  status_uses : int;
  fallback_status_uses : int;
  status_misses : Status_turn.misses;
  last_status_turn : Status_turn.t option;
  refused_slots : int list;
  status_gone_noted : bool;
  moves_out : (int * int) list;
  moves_blocked : (int * int) list;
  status_blocks : int;
  hits : Member_hits.seen;
  ko_risk_spent : float;
  (* The foe's HP and status where RUN was chosen. *)
  ran_from : float option * Catch_state.foe_status option;
}

let empty_counters =
  {
    summary = empty_summary;
    setup_uses = 0;
    wall_move_heals = 0;
    status_uses = 0;
    fallback_status_uses = 0;
    status_misses = Status_turn.no_misses;
    last_status_turn = None;
    refused_slots = [];
    status_gone_noted = false;
    moves_out = [];
    moves_blocked = [];
    status_blocks = 0;
    hits = Member_hits.nothing_seen;
    ko_risk_spent = 0.0;
    ran_from = (None, None);
  }

let bump_turn s = { s with turns = s.turns + 1 }

(* A move turn: the role it belongs to counts it. *)
let record_move policy state c m =
  let c = { c with summary = bump_turn c.summary } in
  if Role_moves.wall_heal policy state m then
    {
      c with
      summary = { c.summary with heals = c.summary.heals + 1 };
      wall_move_heals = c.wall_move_heals + 1;
    }
  else if Role_moves.setup policy state m then
    { c with setup_uses = c.setup_uses + 1 }
  else if Role_moves.status_setter policy.status_setter state m then
    {
      c with
      status_uses = c.status_uses + 1;
      last_status_turn = Status_turn.of_move ~fallback:false state m;
    }
  else if Role_moves.lasting_status policy state m then
    { c with last_status_turn = Status_turn.of_move ~fallback:false state m }
  else if Role_moves.status_setter policy.fallback_status_setter state m then
    {
      c with
      fallback_status_uses = c.fallback_status_uses + 1;
      last_status_turn = Status_turn.of_move ~fallback:true state m;
    }
  else c

let record_command policy state c = function
  | Catch_state.Throw_ball _ ->
      let summary =
        { (bump_turn c.summary) with balls_thrown = c.summary.balls_thrown + 1 }
      in
      { c with summary }
  | Switch_to _ ->
      let summary =
        { (bump_turn c.summary) with switches = c.summary.switches + 1 }
      in
      { c with summary; moves_blocked = [] }
  | Heal_active | Use_medicine _ | Revive _ ->
      let summary =
        { (bump_turn c.summary) with heals = c.summary.heals + 1 }
      in
      { c with summary }
  | Use_move m -> record_move policy state c m
  | Use_battle_item _ -> { c with summary = bump_turn c.summary }
  | Run_away ->
      let foe = Catch_state.(state.foe_hp_ratio, state.foe_status) in
      { c with summary = bump_turn c.summary; ran_from = foe }
  | Pause_for_user _ -> { c with summary = bump_turn c.summary }

let merge_fainted state_fainted tracked =
  List.fold_left
    (fun acc slot -> if List.mem slot acc then acc else slot :: acc)
    state_fainted tracked

let sync_state (state : Catch_state.t) fainted c =
  {
    state with
    moves_out =
      List.fold_left
        (fun acc out -> if List.mem out acc then acc else out :: acc)
        state.moves_out c.moves_out;
    moves_blocked = c.moves_blocked @ state.moves_blocked;
    status_blocks = max state.status_blocks c.status_blocks;
    turn = max state.turn c.summary.turns;
    balls_thrown = max state.balls_thrown c.summary.balls_thrown;
    fainted = merge_fainted state.fainted (c.refused_slots @ fainted);
    setup_uses_done = max state.setup_uses_done c.setup_uses;
    wall_move_heals_done = max state.wall_move_heals_done c.wall_move_heals;
    status_uses_done = max state.status_uses_done c.status_uses;
    status_misses = max state.status_misses c.status_misses.main;
    fallback_status_uses_done =
      max state.fallback_status_uses_done c.fallback_status_uses;
    fallback_status_misses =
      max state.fallback_status_misses c.status_misses.fallback;
    hp_seen = c.hits.hp_seen @ state.hp_seen;
    largest_hit = c.hits.largest_hit @ state.largest_hit;
    ko_risk_spent = Float.max state.ko_risk_spent c.ko_risk_spent;
  }

(* The HP the active member shows now: a drop since it was last seen is a
   hit taken. *)
let observe_hp c (state : Catch_state.t) =
  match state.active_hp_ratio with
  | Some hp ->
      { c with hits = Member_hits.on_field c.hits ~slot:state.active_slot ~hp }
  | None -> c

(* A heal leaves no HP to measure the next hit from. *)
let after_heal policy (state : Catch_state.t) c = function
  | Catch_state.Heal_active | Use_medicine _ ->
      { c with hits = Member_hits.healed c.hits ~slot:state.active_slot }
  | Use_move m when Role_moves.wall_heal policy state m ->
      { c with hits = Member_hits.healed c.hits ~slot:state.active_slot }
  | Revive { slot; _ } -> { c with hits = Member_hits.healed c.hits ~slot }
  | Use_move _ | Switch_to _ | Throw_ball _ | Use_battle_item _ | Run_away
  | Pause_for_user _ ->
      c

(* What the last status move did ({!Status_turn.score}). *)
let score_status_turn ~log c (state : Catch_state.t) =
  let scored =
    Status_turn.score ~log c.last_status_turn state c.status_misses
  in
  {
    c with
    last_status_turn = None;
    status_misses = scored.misses;
    moves_out = Option.to_list scored.move_out @ c.moves_out;
  }

(* Once, when the policy's status users are all given up. *)
let note_status_gone ~log policy (state : Catch_state.t) c =
  match (c.status_gone_noted, Status_users.given_up policy state) with
  | false, Some why ->
      log ("No status user left (" ^ why ^ "): catching without a status");
      { c with status_gone_noted = true }
  | true, _ | false, None -> c

(* A switch the game turned down: that member cannot come in (fainted, or no
   energy left) and counts as fainted for the rest of the battle. *)
let refuse_switch ~log c slot =
  log (Printf.sprintf "Switch to slot %d refused: it cannot come in" slot);
  { c with refused_slots = slot :: c.refused_slots }

(* A move the game would not use: out for the rest of the battle, no turn. *)
let refuse_move ~log (state : Catch_state.t) c m =
  log
    (Printf.sprintf "Move %d of slot %d refused (no PP left): not chosen again"
       m state.active_slot);
  { c with moves_out = (state.active_slot, m) :: c.moves_out }

(* A move the game blocked for now (Taunt): no turn, no use, no miss; it
   stays blocked until its member leaves the field. *)
let block_move ~log policy (state : Catch_state.t) c m =
  log
    (Printf.sprintf "Move %d of slot %d blocked (Taunt): a switch out clears it"
       m state.active_slot);
  let status_blocks =
    if Role_moves.status policy state m then c.status_blocks + 1
    else c.status_blocks
  in
  {
    c with
    moves_blocked = (state.active_slot, m) :: c.moves_blocked;
    status_blocks;
  }

let done_command ~log policy state fainted c cmd =
  let c = after_heal policy state (record_command policy state c cmd) cmd in
  let ko_risk_spent = Chip_choice.spend ~log policy state cmd c.ko_risk_spent in
  let standing = Catch_state.standing_after cmd in
  ( standing fainted,
    { c with ko_risk_spent; refused_slots = standing c.refused_slots } )

let execute_command ~log steps policy state fainted c cmd =
  log ("Action: " ^ Catch_state.describe_command cmd);
  let kept c = Either.Left (fainted, c) in
  match (steps.execute cmd, cmd) with
  | Ok Done, _ -> Either.Left (done_command ~log policy state fainted c cmd)
  | Ok Move_refused, Use_move m -> kept (refuse_move ~log state c m)
  | Ok Move_blocked, Use_move m -> kept (block_move ~log policy state c m)
  | Ok Switch_refused, Switch_to slot -> kept (refuse_switch ~log c slot)
  | Ok Not_held, (Use_medicine item | Use_battle_item item | Revive { item; _ })
    ->
      log ("None of " ^ item ^ " left: not chosen again");
      kept c
  | Ok (Move_refused | Move_blocked | Switch_refused | Not_held), _ ->
      let reason = "game steps refused a command with an answer not its own" in
      Either.Right (Failed { reason; summary = c.summary })
  | Error reason, _ -> Either.Right (Failed { reason; summary = c.summary })

let handle_action_menu ~log ~decide steps policy fainted c state =
  let c = observe_hp (score_status_turn ~log c state) state in
  let state = sync_state state fainted c in
  let c = note_status_gone ~log policy state c in
  match decide state with
  | Catch_state.Pause_for_user reason ->
      log ("Pausing: " ^ reason);
      Either.Right (Paused { reason; summary = c.summary })
  | cmd -> execute_command ~log steps policy state fainted c cmd

let handle_forced_switch ~log steps policy fainted c fainted_slot =
  let fainted =
    if List.mem fainted_slot fainted then fainted else fainted_slot :: fainted
  in
  let c =
    {
      c with
      hits = Member_hits.fainted c.hits ~slot:fainted_slot;
      moves_blocked = [];
    }
  in
  match
    Catch_policy.next_send_in policy ~fainted:(c.refused_slots @ fainted)
  with
  | None ->
      let reason = "no healthy send-in left" in
      log ("Pausing: " ^ reason);
      Either.Right (Paused { reason; summary = c.summary })
  | Some slot -> (
      log (Printf.sprintf "Forced switch: sending in slot %d" slot);
      match steps.send_in slot with
      | Ok () ->
          let summary = { c.summary with switches = c.summary.switches + 1 } in
          Either.Left (fainted, { c with summary })
      | Error reason -> Either.Right (Failed { reason; summary = c.summary }))

let step ~log ~decide steps policy fainted c (ev : (event, string) result) =
  match ev with
  | Error reason -> Either.Right (Failed { reason; summary = c.summary })
  | Ok Caught ->
      log "Target caught!";
      Either.Right (Caught c.summary)
  | Ok No_balls ->
      log "Out of target Poké Balls";
      Either.Right (No_balls c.summary)
  | Ok Foe_ended ->
      log "Wild foe ended the battle";
      Either.Right (Foe_ended c.summary)
  | Ok Foe_fainted ->
      log "Wild foe fainted: not caught";
      Either.Right (Foe_fainted c.summary)
  | Ok Battle_lost ->
      Either.Right (Failed { reason = "battle lost"; summary = c.summary })
  | Ok Got_away ->
      log "Got away safely";
      let foe_hp_ratio, foe_status = c.ran_from in
      Either.Right (Got_away { summary = c.summary; foe_hp_ratio; foe_status })
  | Ok (Unexpected reason) ->
      log ("Pausing on unexpected event: " ^ reason);
      Either.Right (Paused { reason; summary = c.summary })
  | Ok (Action_menu state) ->
      handle_action_menu ~log ~decide steps policy fainted c state
  | Ok (Forced_switch { fainted_slot }) ->
      handle_forced_switch ~log steps policy fainted c fainted_slot

let run ?(log = ignore) ?(fainted = []) ?decide steps policy =
  let decide = Option.value ~default:(Catch_policy.decide policy) decide in
  let rec loop fainted c =
    match step ~log ~decide steps policy fainted c (steps.next_event ()) with
    | Either.Left (fainted, c) -> loop fainted c
    | Either.Right outcome -> outcome
  in
  loop fainted empty_counters
