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

type summary = Catch_counters.summary = {
  turns : int;
  balls_thrown : int;
  switches : int;
  heals : int;
}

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

let empty_summary = Catch_counters.empty_summary

open Catch_counters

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
