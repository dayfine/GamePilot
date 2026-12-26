open Checkpoint_state
open Checkpoint_battles
open Checkpoint_walks
module Failure = Pokemon_engine.Failure

let grind_game_steps t (plan : Grind_plan.t) =
  (* Grind_plan reads one *)
  let patch = List.hd plan.strategy.spot.tiles in
  let find_battle = find_battle t ~pace:plan.strategy.pace ~patch in
  Grind_steps.make ~log:t.config.log ~party:t.party ~walk_to:(walk_to t)
    ~find_battle ~battle:(battle t)

let run_grind t ?cap ~powers plan () =
  Grind.run ?cap ~powers (grind_game_steps t plan) plan

let strategies () =
  Result.map_error
    (Failure.cause ~repeats:true "no_grind_strategies")
    (Grind_plan.load_strategies ())

let run_switch_grind t args =
  let ( let* ) = Result.bind in
  let cap = t.config.grind_cap in
  let* strategies = strategies () in
  let* plan = Grind_plan.decode strategies args in
  let* powers = Lazy.force Trainer_attackers.move_powers in
  let plan = Grind_plan.apply_options t.config.program_options plan in
  Menu_input.run (run_grind t ?cap ~powers plan)

let grind t event args =
  if Story_grind.handles args then Story_grind.run t event args
  else run_switch_grind t args

(* The catches that went to the party join it; the player stands where the
   pacing left them: the patch's tile, or one tile [pace] from it. *)
let after_capture t (plan : Capture_plan.t) (spot : Pacing.spot) result =
  t.party := Capture.party_after !(t.party) result;
  let stands (at : Pokemon_engine.Pose.observed) =
    let at_tile = Pacing.stands_on ~pace:plan.pace spot at.at_tile in
    { at with at_tile; faces = spot.facing }
  in
  t.at <- Option.map stands t.at

let capture_game_steps ~log ~spot ~party (plan : Capture_plan.t) =
  let paced = Capture_steps.make ~log ~spot plan in
  let battle = Capture_steps.sweet_scent_battle ~log in
  let steps =
    match plan.sweet_scent_slot with
    | None -> Ok paced
    | Some slot -> Capture_steps.with_sweet_scent ~battle ~slot ~party paced
  in
  match steps with
  | Ok steps -> steps
  | Error message -> Menu_input.fail "sweet_scent_slot" message

let run_capture t (plan : Capture_plan.t) () =
  let log = t.config.log in
  log ("Capture: " ^ Capture_plan.describe plan ^ ".");
  let spot = ref (Pacing.on_patch (Option.bind t.at (fun at -> at.faces))) in
  let party = Party_roster.size !(t.party) in
  let game_steps = capture_game_steps ~log ~spot ~party plan in
  let result =
    Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
        Capture.run game_steps plan ~party)
  in
  after_capture t plan !spot result;
  let message = Capture.message plan result in
  log message;
  match result.end_ with
  | All_caught -> ()
  | end_ -> Menu_input.fail ("capture_" ^ Capture.end_name end_) message

let capture t (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Capture_plan.decode args) (fun plan ->
      let plan = Capture_plan.apply_options t.config.program_options plan in
      Menu_input.run (run_capture t plan))

(* The battles paced for from the tile the action starts on, and the player
   back on it afterwards, facing [pace] (mg-05a declares it so). *)
let run_berry_pp t (plan : Berry_pp.plan) () =
  let start = Paced_battle.reckoned t.at in
  let game_steps : Berry_pp.game_steps =
    {
      lead = (fun () -> species_at t 1);
      known_moves = known_moves t;
      find_battle = find_battle t ~pace:plan.pace ~patch:start.at_tile;
      battle = battle t;
      log = t.config.log;
    }
  in
  Berry_pp.run game_steps plan;
  Menu_input.raise_error
    (walk_to t (Paced_battle.back_on_patch ~pace:plan.pace start))

let prepare_berry_pp t (_ : Pokemon_engine.Plan.event) args =
  Result.bind (Berry_pp.decode args) (fun plan ->
      let plan = Berry_pp.apply_options t.config.program_options plan in
      Menu_input.run (run_berry_pp t plan))

let double_battle t (_ : Pokemon_engine.Plan.event) args =
  let game_steps =
    Mail_glitch_battle.live_game_steps ~log:t.config.log
      ~species_at:(species_at t) ~known_moves:(known_moves t)
      ~battle:(battle_on t)
  in
  Result.bind (Mail_glitch_battle.decode args) (fun plan ->
      let plan =
        Mail_glitch_battle.apply_options t.config.program_options plan
      in
      Menu_input.run (fun () -> Mail_glitch_battle.run game_steps plan))

(* The plan's [train] (Trainer_battles) and [battle] (Scene_battle). *)
let train t event battles =
  declared t event
    (Trainer_battles.play ~log:t.config.log ~fight:(battle t) ~battles ())

let rival_encounter_of_why why =
  let has sub =
    let n = String.length sub in
    let rec go i =
      if i + n > String.length why then false
      else if String.sub why i n = sub then true
      else go (i + 1)
    in
    go 0
  in
  if has "TRAINER_RIVAL_CERULEAN" then Some Frlg_battle.Rival_teams.Cerulean
  else if has "TRAINER_RIVAL_SS_ANNE" then Some Ss_anne
  else if has "TRAINER_RIVAL_POKEMON_TOWER" then Some Pokemon_tower
  else if has "TRAINER_RIVAL_SILPH" then Some Silph
  else if has "TRAINER_RIVAL_ROUTE22_LATE" then Some Route22_late
  else if has "TRAINER_CHAMPION_FIRST" then Some Champion
  else None

let foes_from_why why =
  let after_colon =
    match String.index_opt why ':' with
    | Some i ->
        Frlg_battle.Move_matchup.foes_from_text
          (String.sub why (i + 1) (String.length why - i - 1))
    | None -> []
  in
  match after_colon with
  | _ :: _ -> after_colon
  | [] -> Frlg_battle.Move_matchup.foes_from_text why

let foes_for_event t (event : Pokemon_engine.Plan.event) =
  match rival_encounter_of_why event.why with
  | None -> foes_from_why event.why
  | Some encounter -> (
      match Choose_starter.starter_from_options t.config.program_options with
      | Ok starter -> Frlg_battle.Rival_teams.foes ~starter ~encounter
      | Error _ -> foes_from_why event.why)

let story_script t (event : Pokemon_engine.Plan.event) =
  match t.party_moves with
  | None -> None
  | Some party -> (
      let foes = foes_for_event t event in
      match Trainer_attackers.plan_for_foes ~foes party with
      | Ok plan -> Some (Trainer_battles.damage_script plan)
      | Error _ -> None)

let foe_chooser ~log t foes =
  match (foes, t.party_moves) with
  | _ :: _, Some ((lead : Room_policy.member) :: _) when lead.slot = 1 ->
      Foe_moves.slots_for_foe ~log foes lead
  | _ -> Foe_moves.none

let story_battle t event may_lose =
  ensure_party_moves_if_overworld t;
  let script = story_script t event in
  let foes = foes_for_event t event in
  let fight = Foe_moves.battle_on t (foe_chooser ~log:t.config.log t foes) in
  declared t event
    (Scene_battle.play ?script ~log:t.config.log ~fight ~may_lose ())
