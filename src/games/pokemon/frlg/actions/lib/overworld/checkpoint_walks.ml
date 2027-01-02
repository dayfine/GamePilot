open Frlg_overworld
open Checkpoint_state
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

let route_from w (at : Pokemon_engine.Pose.observed) target =
  Result.bind (Route_target.place_of w at) (fun from ->
      Route_target.plan w ~from ~facing:at.faces target
      |> Result.map (fun legs -> (from, legs)))

(* A walk tile where two trainers see the player (e.g. Kindle Road's joggers)
   can start a second battle before the first settles to a quiet overworld;
   keep fighting until the overworld goes quiet (capped so a loop fails). *)
let max_chained_trainers = 4

let rec fight_chain ~log ~play n =
  match play () with
  | Error (e : Failure.cause) when e.code = "battle" && n < max_chained_trainers
    ->
      log
        (Printf.sprintf
           "Route: another trainer started a battle (%d/%d); fighting." (n + 1)
           max_chained_trainers);
      fight_chain ~log ~play (n + 1)
  | res -> res

(* After a trainer battle every member with a status badge gets a Full Heal:
   a poison left on would take HP on every step and every later turn, and the
   catching leads must start a catch healthy. HP is left to the plan's heals. *)
let status_items = [ "full-heal"; "antidote"; "parlyz-heal" ]

let first_held_status_item (steps : Party_heal.game_steps) =
  List.find_opt
    (fun item ->
      match steps.count_item item with Some n -> n > 0 | None -> false)
    status_items

let is_statused (m : Frlg_readers.Party_health.member_health) =
  m.status = Some Frlg_readers.Party_health.Statused

let apply_status_cure ~log (steps : Party_heal.game_steps) statused =
  match first_held_status_item steps with
  | None -> log "Party heal: no status cure in bag; leaving statused."
  | Some item ->
      List.iter
        (fun (m : Frlg_readers.Party_health.member_health) ->
          steps.use_item ~item ~slot:m.slot)
        statused

let cure_statuses t =
  let steps = Party_heal.live_game_steps ~log:t.config.log in
  let cure () =
    let statused = List.filter is_statused (steps.read_party_health ()) in
    if statused <> [] then apply_status_cure ~log:t.config.log steps statused
  in
  Menu_input.run cure

(* With --options battler=SPECIES, that member fights, switched in on the
   first turn; else the lead, its moves ranked with its own type's bonus (the
   foes are not known before the battle), and the backups. *)
let trainer_script t party =
  match
    Run_options.find t.config.program_options Trainer_attackers.battler_option
  with
  | Some battler ->
      Result.map Trainer_battles.battler_script
        (Trainer_attackers.plan_led_by ~battler party)
  | None ->
      Result.map Trainer_battles.damage_script
        (Trainer_attackers.plan_for_foes ~foes:[] party)

(* A trainer battle on the walk: the attackers chosen from the party read
   before it ([party]), the lead's moves ranked against each foe as it comes
   out, or, with none read, the lead's moves in slot order; then the statuses
   it left are cured. *)
let fight_trainer t party () =
  let chooser =
    Foe_moves.walk_chooser ~log:t.config.log ~options:t.config.program_options
      party
  in
  let fight script =
    let play () =
      Trainer_battles.play ?script ~log:t.config.log
        ~fight:(Foe_moves.battle_on t chooser)
        ~battles:1 ()
    in
    Result.bind (fight_chain ~log:t.config.log ~play 1) (fun () ->
        cure_statuses t)
  in
  match party with
  | None -> fight None
  | Some party ->
      Result.bind (trainer_script t party) (fun script -> fight (Some script))

let walker ?party ?(watch_trainers = false) ?(fight_wild = false)
    ?(world_of = Fun.id) ?gait t : Route_walk.t =
  let fight = fight_trainer t party in
  {
    world = world_of t.world;
    gait = Option.value gait ~default:t.config.gait;
    flee = (if fight_wild then fight else t.config.flee);
    fight_trainer = fight;
    watch_trainers;
    walked = t.walked;
    delays = walk_delays t;
    log = t.config.log;
  }

(* A walk that fights trainers reads the party's moves first: once a battle
   has started, the summaries cannot be read. A read is kept for the next such
   walk until an event that may change the moves forgets it
   (Checkpoint_state.forget_party_moves): over a minute on the console. *)
let party_for ~needs_moves t =
  match (needs_moves, t.party_moves) with
  | false, _ -> Ok None
  | true, Some party ->
      t.config.log
        "Party: the moves as read before, nothing changed them since.";
      Ok (Some party)
  | true, None ->
      Result.map
        (fun party ->
          t.party_moves <- Some party;
          Some party)
        (Trainer_attackers.read_with_kept ~log:t.config.log ~kept:t.kept_party)

(* A Fly with no slot given finds its member in the party's moves, read as a
   trainer walk reads them and kept the same way. *)
let checkpoint_fly_game_steps t : Fly_args.game_steps =
  {
    read_party_moves =
      (fun () ->
        Result.map (Option.value ~default:[]) (party_for ~needs_moves:true t));
  }

let arrived t (ended : Route_walk.at) =
  t.at <- Some (Route_target.observed_of t.world ended.place ended.facing)

let walk_legs ?gait ~watch_trainers ?(fight_wild = false) ~world_of t
    (at : Pokemon_engine.Pose.observed) (place, legs) =
  Result.bind
    (party_for ~needs_moves:(watch_trainers || fight_wild) t)
    (fun party ->
      Route_walk.walk
        (walker ?party ~watch_trainers ~fight_wild ~world_of ?gait t)
        { place; facing = at.faces }
        legs)

let walk_from ?gait ?(watch_trainers = false) ?(fight_wild = false)
    ?(avoid_holes = true) t (at : Pokemon_engine.Pose.observed) target =
  let world_of w = Frlg_steps.with_avoid_holes w ~avoid_holes in
  match route_from (world_of t.world) at target with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok route ->
      Result.map (arrived t)
        (walk_legs ?gait ~watch_trainers ~fight_wild ~world_of t at route)

let no_position = Failure.cause "position_unknown" "no position to walk from"

let walk_to ?gait ?watch_trainers ?fight_wild ?avoid_holes t
    (target : Pokemon_engine.Pose.grid) =
  match t.at with
  | None -> Error no_position
  | Some at ->
      walk_from ?gait ?watch_trainers ?fight_wild ?avoid_holes t at target

let route_outdoors w (at : Pokemon_engine.Pose.observed) =
  Result.bind (Route_target.place_of w at) (fun from ->
      Route_target.plan_outdoors w ~from ~facing:at.faces
      |> Result.map (fun legs -> (from, legs)))

let walk_outdoors_from t at =
  match route_outdoors t.world at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok route ->
      Result.map (arrived t)
        (walk_legs ~watch_trainers:false ~world_of:Fun.id t at route)

let walk_outdoors t =
  match t.at with
  | None -> Error no_position
  | Some at -> walk_outdoors_from t at

(* The plan's [step] (Route_step.step). *)
let step_from t (at : Pokemon_engine.Pose.observed) direction =
  match Route_target.place_of t.world at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok place ->
      Route_step.step (walker t) { place; facing = at.faces } direction

let early_pallet_map = function
  | Some
      ( "PalletTown" | "PalletTown_PlayersHouse_1F"
      | "PalletTown_PlayersHouse_2F" | "PalletTown_ProfessorOaksLab" ) ->
      true
  | _ -> false

let log_move_read_error t (cause : Failure.cause) =
  t.config.log
    (Printf.sprintf
       "Party: could not read moves (%s: %s); falling back to slot order."
       cause.code cause.detail)

let ensure_party_moves t =
  if t.party_moves = None && not (early_pallet_map (map_now t)) then
    Result.iter_error (log_move_read_error t) (party_for ~needs_moves:true t)

let in_quiet_overworld () =
  match Effects.read () with
  | None -> false
  | Some m ->
      let f = Frlg_readers.Screen_facts.of_measurements m in
      f.fade = Screen_state.Fade.No_fade && (not f.battle) && not f.dialog

let ensure_party_moves_if_overworld t =
  if t.party_moves = None && in_quiet_overworld () then ensure_party_moves t

let trainer_line_max_tiles = 4
let trainer_line_watch_ms = 2500
let trainer_wait_watch_ms = 30000

let trainer_or_wild m =
  Frlg_readers.Dialog.dialog_up m || Frlg_readers.Battle_screen.battle_shows m

let trainer_line_probes =
  Frlg_readers.Screen_facts.probes @ Frlg_battle.Battle_look.probes

let await_trainer_dialog () =
  match
    Effects.with_probes Frlg_readers.Screen_facts.probes (fun () ->
        Effects.await ~timeout_ms:trainer_wait_watch_ms
          Frlg_readers.Dialog.dialog_up)
  with
  | Effects.Holds _ -> Ok ()
  | Effects.Timeout ->
      Error
        (Failure.cause "trainer_wait_timeout"
           "trainer dialog did not show before timeout")

let step_trainer_wait t at direction =
  let* ended = step_from t at direction in
  arrived t ended;
  await_trainer_dialog ()

let await_trainer_line () =
  Effects.with_probes trainer_line_probes (fun () ->
      Effects.await ~timeout_ms:trainer_line_watch_ms trainer_or_wild)

let step_trainer_line t at direction =
  let rec go remaining at =
    if remaining <= 0 then Ok ()
    else
      let* ended = step_from t at direction in
      let next = Route_target.observed_of t.world ended.place ended.facing in
      arrived t ended;
      after_line_step (remaining - 1) next
  and after_line_step remaining next =
    match await_trainer_line () with
    | Effects.Holds m when Frlg_readers.Dialog.dialog_up m -> Ok ()
    | Effects.Holds _ ->
        let* () = t.config.flee () in
        go remaining next
    | Effects.Timeout -> go remaining next
  in
  go trainer_line_max_tiles at

let step_may_battle t (event : Pokemon_engine.Plan.event) =
  match event.way with
  | Some ("trainer_line" | "trainer_wait") -> true
  | _ -> battle_ahead t event

let step t (event : Pokemon_engine.Plan.event) direction =
  let run at =
    if step_may_battle t event then ensure_party_moves t;
    match event.way with
    | Some "trainer_line" -> step_trainer_line t at direction
    | Some "trainer_wait" -> step_trainer_wait t at direction
    | _ -> Result.map (arrived t) (step_from t at direction)
  in
  Result.bind (Option.to_result ~none:no_position t.at) run |> declared t event

(* The plan's [legs] (Fixed_legs), walked as a route is. *)
let fixed_route w (at : Pokemon_engine.Pose.observed) legs =
  match Route_target.place_of w at with
  | Error e -> Error (Failure.cause ~repeats:true "no_route" e)
  | Ok from ->
      Fixed_legs.plan w ~from legs
      |> Result.map (fun walk -> (from, walk))
      |> Result.map_error (Failure.cause ~repeats:true "bad_legs")

let walk_fixed_legs ?gait ?(watch_trainers = true) ?(fight_wild = false) t legs
    =
  let* at = Option.to_result ~none:no_position t.at in
  let* route = fixed_route t.world at legs in
  Result.map (arrived t)
    (walk_legs ?gait ~watch_trainers ~fight_wild ~world_of:Fun.id t at route)

let walk_tap_legs = Tap_walk.walk_legs
