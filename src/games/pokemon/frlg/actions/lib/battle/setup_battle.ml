open Checkpoint_state
open Frlg_readers
module J = Json_field
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind

type config = {
  setup_spa : int;
  setup_accuracy : int;
  setup_outspeed : bool;
  setup_guard_accuracy : bool;
}

type item_kind =
  | Heal
  | Sleep
  | Par
  | Other_status
  | Guard_spec
  | X_special
  | X_speed
  | X_accuracy

type pending = { slugs : string list; needs_party : bool; kind : item_kind }

type state = {
  mutable spa : int;
  mutable speed : int;
  mutable accuracy : int;
  mutable mist_used : bool;
  mutable no_sleep : bool;
  mutable no_par : bool;
  mutable no_other : bool;
  mutable exhausted : string list;
  mutable pending : pending option;
}

let fresh_state () =
  {
    spa = 0;
    speed = 0;
    accuracy = 0;
    mist_used = false;
    no_sleep = false;
    no_par = false;
    no_other = false;
    exhausted = [];
    pending = None;
  }

let int_or ~default key args =
  match J.find key args with Some (`Int n) -> n | _ -> default

let bool_or ~default key args =
  match J.find key args with Some (`Bool b) -> b | _ -> default

let decode_config args =
  {
    setup_spa = int_or ~default:0 "setup_spa" args;
    setup_accuracy = int_or ~default:0 "setup_accuracy" args;
    setup_outspeed = bool_or ~default:false "setup_outspeed" args;
    setup_guard_accuracy = bool_or ~default:false "setup_guard_accuracy" args;
  }

let heal_floor = 0.50
let heavy_heal_floor = 0.35
let setup_hp_floor = 0.55

let heavy_heal_slugs =
  [ "full-restore"; "hyper-potion"; "super-potion"; "potion" ]

let light_heal_slugs =
  [ "super-potion"; "hyper-potion"; "full-restore"; "potion" ]

let sleep_slugs = [ "full-heal"; "awakening"; "full-restore" ]
let par_slugs = [ "full-heal"; "parlyz-heal"; "full-restore" ]

let other_status_slugs =
  [ "full-heal"; "antidote"; "burn-heal"; "full-restore" ]

let exhausted state slug = List.mem slug state.exhausted

let next_setup cfg state =
  let candidates =
    [
      (cfg.setup_guard_accuracy && not state.mist_used, "guard-spec", Guard_spec);
      (state.spa < cfg.setup_spa, "x-special", X_special);
      (cfg.setup_outspeed && state.speed < 1, "x-speed", X_speed);
      (state.accuracy < cfg.setup_accuracy, "x-accuracy", X_accuracy);
    ]
  in
  List.find_map
    (fun (needed, slug, kind) ->
      if needed && not (exhausted state slug) then
        Some { slugs = [ slug ]; needs_party = false; kind }
      else None)
    candidates

let heal_allowed ~log history hp =
  let view = Heal_policy.Hit_history.view !history ~rule:0 ~hp ~max_hp:1.0 in
  match Heal_policy.Heal_guard.decide view with
  | Heal _ -> true
  | Attack reason ->
      log ("Setup battle heal skipped: " ^ reason ^ ".");
      false

let status_cure state = function
  | Some Battle_hud.Asleep when not state.no_sleep ->
      Some { slugs = sleep_slugs; needs_party = true; kind = Sleep }
  | Some Battle_hud.Paralyzed when not state.no_par ->
      Some { slugs = par_slugs; needs_party = true; kind = Par }
  | Some Battle_hud.Other_status when not state.no_other ->
      Some
        { slugs = other_status_slugs; needs_party = true; kind = Other_status }
  | _ -> None

let hp_heal ~log history hp_val status =
  if hp_val < heal_floor && heal_allowed ~log history hp_val then
    let slugs =
      if hp_val < heavy_heal_floor || status <> Some Battle_hud.Healthy then
        heavy_heal_slugs
      else light_heal_slugs
    in
    Some { slugs; needs_party = true; kind = Heal }
  else None

let rec first_some = function
  | [] -> None
  | f :: rest -> ( match f () with Some _ as x -> x | None -> first_some rest)

let decide_item ~log cfg history state =
  let hp = Option.bind (Effects.read ()) Battle_hud.player_hp_ratio in
  history := Heal_policy.Hit_history.menu !history ~hp;
  let status = Option.bind (Effects.read ()) Battle_hud.player_status in
  let hp_val = Option.value hp ~default:1.0 in
  let sleep () =
    if status = Some Battle_hud.Asleep && not state.no_sleep then
      Some { slugs = sleep_slugs; needs_party = true; kind = Sleep }
    else None
  in
  let setup () =
    if hp_val >= setup_hp_floor then next_setup cfg state else None
  in
  first_some
    [
      sleep;
      (fun () -> hp_heal ~log history hp_val status);
      (fun () -> status_cure state status);
      setup;
    ]

let record_used state = function
  | Guard_spec -> state.mist_used <- true
  | X_special -> state.spa <- state.spa + 1
  | X_speed -> state.speed <- state.speed + 1
  | X_accuracy -> state.accuracy <- state.accuracy + 1
  | Heal | Sleep | Par | Other_status -> ()

let record_missing state p =
  match p.kind with
  | Sleep -> state.no_sleep <- true
  | Par -> state.no_par <- true
  | Other_status -> state.no_other <- true
  | Guard_spec | X_special | X_speed | X_accuracy ->
      state.exhausted <- p.slugs @ state.exhausted
  | Heal -> ()

let is_setup_kind = function
  | Guard_spec | X_special | X_speed | X_accuracy -> true
  | Heal | Sleep | Par | Other_status -> false

let rec apply_pending ~log cfg history state p =
  match
    Checkpoint_battles.use_bag_item ~log ~needs_party:p.needs_party p.slugs
  with
  | Some _ ->
      record_used state p.kind;
      if p.needs_party then
        history := Heal_policy.Hit_history.acted !history (Heal 0);
      true
  | None -> (
      record_missing state p;
      match if is_setup_kind p.kind then next_setup cfg state else None with
      | Some next -> apply_pending ~log cfg history state next
      | None -> false)

let wrap_steps ~log cfg
    (base : Bag_screen.pocket Pokemon_battle.Battle.game_steps) =
  let history = ref Heal_policy.Hit_history.start in
  let state = fresh_state () in
  let active_hp_low () =
    state.pending <- decide_item ~log cfg history state;
    Option.is_some state.pending
  in
  let use_item (item : Bag_screen.pocket Pokemon_battle.Battle.item) =
    match state.pending with
    | Some p when item.row < 0 ->
        state.pending <- None;
        apply_pending ~log cfg history state p
    | _ -> base.use_item item
  in
  let use_move ~slot ~target ~expect =
    let res = base.use_move ~slot ~target ~expect in
    (match res with
    | Chosen -> history := Heal_policy.Hit_history.acted !history Attack
    | Refused | Blocked | Other_move _ | Not_done _ -> ());
    res
  in
  { base with active_hp_low; use_item; use_move }

let read_forget_list () : Pokemon_battle.Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init 4 Summary_moves.read_row;
  }

let decode_foes args =
  match J.find "foes" args with
  | Some (`List xs) ->
      List.filter_map (function `String s -> Some s | _ -> None) xs
  | _ -> []

let choose_slots_for ~log foes party () =
  match (foes, party) with
  | _ :: _, Some ((lead : Room_policy.member) :: _) when lead.slot = 1 -> (
      match Checkpoint_battles.read_active_foe ~log foes with
      | None -> None
      | Some foe -> (
          match Trainer_attackers.plan_for_foes ~foes:[ foe ] [ lead ] with
          | Ok p -> Some p.lead
          | Error _ -> None))
  | _ -> None

let run_battle t cfg ~choose_slots script =
  let log = t.config.log in
  let base =
    Frlg_battle.Battle_steps.make ~log ~read_forget_list
      ~is_switch_offer:Switch_offer.read ~choose_slots ()
  in
  let steps = wrap_steps ~log cfg base in
  let probes = Frlg_battle.Battle_look.probes @ Battle_hud.probes in
  Effects.with_probes probes (fun () ->
      Pokemon_battle.Scripted_battle.run ~log steps script)

let run t event args =
  let log = t.config.log in
  let cfg = decode_config args in
  let foes = decode_foes args in
  log
    (Printf.sprintf "Setup battle: goals spa=%d speed=%b acc=%d guard=%b."
       cfg.setup_spa cfg.setup_outspeed cfg.setup_accuracy
       cfg.setup_guard_accuracy);
  let* script =
    match t.party_moves with
    | None -> Ok None
    | Some party ->
        Result.map
          (fun plan -> Some (Trainer_battles.damage_script plan))
          (Trainer_attackers.plan_for_foes ~foes party)
  in
  let choose_slots = choose_slots_for ~log foes t.party_moves in
  let fight = run_battle t cfg ~choose_slots in
  let res =
    Scene_battle.play ?script ~log ~fight ~may_lose:false () |> declared t event
  in
  forget_party_moves t;
  res
