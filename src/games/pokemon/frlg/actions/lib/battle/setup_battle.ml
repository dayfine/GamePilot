open Checkpoint_state
open Frlg_readers
open Battle_policy
module Args = Setup_battle_args
module Failure = Pokemon_engine.Failure

let ( let* ) = Result.bind
let setup_max_item_uses = 25
let setup_max_menus = 80
let setup_event_timeout_ms = 180_000
let default_max_hp = 160.0
let default_lead_speed = 95

let hud_status = function
  | Some Battle_hud.Asleep -> Turn_policy.Asleep
  | Some Paralyzed -> Paralyzed
  | Some Other_status -> Poisoned_or_burned
  | Some Healthy | None -> Healthy

let index_of_foe ~from foes name =
  match
    List.find_index
      (fun s -> s = name)
      (List.filteri (fun i _ -> i >= from) foes)
  with
  | Some off -> from + off
  | None -> Option.value (List.find_index (fun s -> s = name) foes) ~default:0

let hp_retry_ms = 80
let hp_retry_tries = 5

let read_hp_ratio ~default =
  let rec loop tries =
    match Option.bind (Effects.read ()) Battle_hud.player_hp_ratio with
    | Some r -> r
    | None when tries > 0 ->
        ignore (Effects.submit [ Wire.Wait { wait_ms = hp_retry_ms } ]);
        loop (tries - 1)
    | None -> default
  in
  loop hp_retry_tries

let current_view ~log foes ~surf_empty ~last_hp_ratio ~last_foe_index :
    float * int * Turn_policy.view =
  let hp_ratio = read_hp_ratio ~default:last_hp_ratio in
  let m = Effects.read () in
  let foe_fill =
    Option.value (Option.bind m Battle_hud.foe_hp_ratio) ~default:1.0
  in
  let status = hud_status (Option.bind m Battle_hud.player_status) in
  let foe_name =
    match Checkpoint_battles.read_active_foe ~log foes with
    | Some s -> s
    | None -> ( match foes with s :: _ -> s | [] -> "?")
  in
  let foe_index = index_of_foe ~from:last_foe_index foes foe_name in
  ( hp_ratio,
    foe_index,
    {
      hp = hp_ratio *. default_max_hp;
      max_hp = default_max_hp;
      status;
      lead_speed = default_lead_speed;
      foe_index;
      foe_name;
      foe_fill;
      foe_charging = false;
      sun_turns = 0;
      surf_empty;
    } )

let zero_item bag item =
  List.map (fun (k, v) -> if k = item then (k, 0) else (k, v)) bag

type game_steps = {
  read_view :
    surf_empty:bool ->
    last_hp_ratio:float ->
    last_foe_index:int ->
    float * int * Turn_policy.view;
  use_bag_item : needs_party:bool -> string -> bool;
}

let use_setup_item ~log ~needs_party item =
  match Checkpoint_battles.use_bag_item ~log ~needs_party [ item ] with
  | Ok (Some _) -> true
  | Ok None -> false
  | Error c ->
      log ("Setup battle: " ^ Failure.cause_to_string c);
      false

let battle_game_steps ~log foes =
  { read_view = current_view ~log foes; use_bag_item = use_setup_item ~log }

type runtime = {
  mutable st : Turn_policy.state;
  mutable bag : (string * int) list;
  mutable pending : (string * bool * Turn_policy.view) option;
  mutable item_failed : bool;
      (** The item step of this menu failed: the next question is asked at the
          same menu. *)
  mutable surf_empty : bool;
  mutable last_hp_ratio : float;
  mutable last_foe_index : int;
}

let new_runtime ?budget () =
  {
    st = Turn_policy.start ?budget ();
    bag = Args.default_bag;
    pending = None;
    item_failed = false;
    surf_empty = false;
    last_hp_ratio = 1.0;
    last_foe_index = 0;
  }

let record_used rt view slug =
  rt.st <- Turn_policy.item_used rt.st view slug;
  rt.bag <- Fight_budget.spend_bag rt.bag slug;
  if slug = "elixir" || slug = "max-elixir" then rt.surf_empty <- false

let choose ~log ~same_menu policy rt view =
  let st, decision =
    Turn_policy.choose ~same_menu policy ~bag:rt.bag rt.st view
  in
  rt.st <- st;
  log ("Setup battle: " ^ Turn_policy.state_line st view decision);
  decision

let rec try_use_item ~log policy game_steps rt view ~item ~party_member =
  if game_steps.use_bag_item ~needs_party:party_member item then (
    record_used rt view item;
    true)
  else (
    rt.bag <- zero_item rt.bag item;
    match choose ~log ~same_menu:true policy rt view with
    | Turn_policy.Attack _ -> false
    | Use_item { item; party_member; _ } ->
        try_use_item ~log policy game_steps rt view ~item ~party_member)

let item_due ~log policy game_steps rt =
  let hp_ratio, foe_index, view =
    game_steps.read_view ~surf_empty:rt.surf_empty
      ~last_hp_ratio:rt.last_hp_ratio ~last_foe_index:rt.last_foe_index
  in
  rt.last_hp_ratio <- hp_ratio;
  rt.last_foe_index <- Int.max rt.last_foe_index foe_index;
  let same_menu = rt.item_failed in
  rt.item_failed <- false;
  match choose ~log ~same_menu policy rt view with
  | Use_item { item; party_member; _ } ->
      rt.pending <- Some (item, party_member, view);
      true
  | Attack _ ->
      rt.pending <- None;
      false

let use_due_item ~log policy game_steps rt =
  match rt.pending with
  | None -> false
  | Some (item, party_member, view) ->
      rt.pending <- None;
      let used =
        try_use_item ~log policy game_steps rt view ~item ~party_member
      in
      rt.item_failed <- not used;
      used

let wrap_steps ~log policy foes rt
    (base : Bag_screen.pocket Pokemon_battle.Battle.game_steps) =
  let game_steps = battle_game_steps ~log foes in
  let active_hp_low () = item_due ~log policy game_steps rt in
  let use_item (item : Bag_screen.pocket Pokemon_battle.Battle.item) =
    if Option.is_some rt.pending && item.row < 0 then
      use_due_item ~log policy game_steps rt
    else base.use_item item
  in
  let move_result_name : Pokemon_battle.Battle.move_result -> string = function
    | Chosen -> "chosen"
    | Refused -> "refused"
    | Blocked -> "blocked"
    | Other_move s -> "other(" ^ s ^ ")"
    | Not_done s -> "not_done(" ^ s ^ ")"
  in
  let use_move ~slot ~target ~expect =
    let res = base.use_move ~slot ~target ~expect in
    log
      (Printf.sprintf "Setup battle: move slot %d -> %s." slot
         (move_result_name res));
    (match res with
    | Chosen -> rt.st <- Turn_policy.attacked rt.st
    | Refused -> rt.surf_empty <- true
    | Blocked | Other_move _ | Not_done _ -> ());
    res
  in
  { base with active_hp_low; use_item; use_move }

let read_forget_list () : Pokemon_battle.Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init 4 Summary_moves.read_row;
  }

let without_reserved reserve (lead : Room_policy.member) =
  match (reserve, lead.moves) with
  | [], _ | _, None -> lead
  | _, Some moves ->
      let masked =
        List.map (fun m -> if List.mem m reserve then "" else m) moves
      in
      if List.exists (fun m -> m <> "") masked then
        { lead with moves = Some masked }
      else lead

let lead_slots_for ~log ~reserve rt foes lead =
  let lead = without_reserved reserve lead in
  match Checkpoint_battles.read_active_foe ~log foes with
  | None -> None
  | Some foe ->
      Trainer_attackers.plan_for_foes ~spa_stage:rt.st.spa
        ~acc_stage:rt.st.accuracy ~foes:[ foe ] [ lead ]
      |> Result.to_option
      |> Option.map (fun (p : Frlg_battle.Attack_choice.plan) -> p.lead)

let choose_slots_for ~log ~reserve rt foes party () =
  match (foes, party) with
  | _ :: _, Some ((lead : Room_policy.member) :: _) when lead.slot = 1 ->
      lead_slots_for ~log ~reserve rt foes lead
  | _ -> None

let with_setup_budget (script : _ Pokemon_battle.Battle_script.t) =
  let heal =
    Option.map
      (fun (h : _ Pokemon_battle.Battle_script.heal) ->
        { h with max_uses = setup_max_item_uses })
      script.heal
  in
  {
    script with
    heal;
    max_menus = setup_max_menus;
    event_timeout_ms = setup_event_timeout_ms;
  }

let run_battle t policy ~budget ~foes ~reserve script =
  let log = t.config.log in
  let rt = new_runtime ?budget () in
  let choose_slots = choose_slots_for ~log ~reserve rt foes t.party_moves in
  let level_up =
    Battle_level_up_steps.make ~read_forget_list
      ~is_switch_offer:Switch_offer.read ~log ()
  in
  let base =
    Frlg_battle.Battle_steps.make ~log ~level_up
      ~is_switch_offer:Switch_offer.read ~choose_slots ()
  in
  let steps = wrap_steps ~log policy foes rt base in
  let probes = Frlg_battle.Battle_look.probes @ Battle_hud.probes in
  Effects.with_probes probes (fun () ->
      Pokemon_battle.Scripted_battle.run ~log steps (with_setup_budget script))

let filter_party_reserved reserve = function
  | (lead : Room_policy.member) :: rest when lead.slot = 1 ->
      without_reserved reserve lead :: rest
  | party -> party

let script_for ~policy ~foes ~reserve = function
  | None -> Ok None
  | Some party ->
      let goals = policy.Turn_policy.goals in
      Trainer_attackers.plan_for_foes ~spa_stage:goals.spa
        ~acc_stage:goals.accuracy ~foes
        (filter_party_reserved reserve party)
      |> Result.map (fun plan -> Some (Trainer_battles.damage_script plan))

let run t event args =
  let log = t.config.log in
  let foes = Args.string_list "foes" args in
  let reserve = Args.string_list "reserve_moves" args in
  let policy = Args.decode_policy ~foes args in
  let budget = Args.decode_budget args in
  let g = policy.goals in
  log
    (Printf.sprintf "Setup battle: goals spa=%d speed=%b acc=%d guard=%b." g.spa
       g.outspeed g.accuracy g.guard_accuracy);
  Checkpoint_walks.ensure_party_moves_if_overworld t;
  let* script = script_for ~policy ~foes ~reserve t.party_moves in
  let fight = run_battle t policy ~budget ~foes ~reserve in
  let res =
    Scene_battle.play ?script ~log ~fight ~may_lose:false () |> declared t event
  in
  forget_party_moves t;
  res
