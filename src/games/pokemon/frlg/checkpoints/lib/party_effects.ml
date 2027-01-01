module P = Pokemon_engine.Plan
module Pa = Pokemon_engine.Pokemon_action
module A = Frlg_actions
module R = A.Action_requests

type change =
  | Keeps
  | Battles
  | Removes of int list
  | Swaps of int * int
  | From_slot of int
  | From_species of string
  | Unknown

let maximum_level = 100

(* The slot evolve_member and candy_level use when --options leaves it out
   (Candy_actions). *)
let default_option_slot = 1

(* Named actions that leave the members it holds as they are: menus, field
   moves, saves, and the catches and gifts that join at the end of the party
   (a catch gives no experience in Gen 3; the catch actions flee other
   encounters; the Day Care man's egg joins last). *)
let keeping_actions =
  [
    "mart";
    "save_game";
    "ferry";
    "lift_floor";
    "safari_retire";
    "scripted_walk";
    "check_party_marks";
    "check_box_slot";
    "check_deposit_slot";
    "move_item_to_top";
    "close_trainer_card";
    "talk_check";
    "register_bike";
    "ride_bike";
    "center_enter";
    "center_exit";
    "capture";
    "wild_rng";
    "static_rng";
    "roamer_catch";
    "gift_rng";
    "revive_fossil";
    A.Daycare_take.name;
    A.Daycare_collect_egg.name;
    A.Daycare_decline_egg.name;
    A.Release_box_args.action;
    A.Living_dex_tour.action;
  ]

(* Named actions that use the member in --options slot. *)
let option_slot_actions = [ "evolve_member"; "candy_level" ]

(* Named actions that fight. *)
let battle_actions = [ "grind" ]

let of_member : A.Action_args.member -> change = function
  | Species s -> From_species s
  | Slot k -> From_slot k

let of_swap : R.swap -> change list = function
  | Slots (a, b) -> [ Swaps (a, b) ]
  | By_species (s, target) -> [ From_species s; From_slot target ]
  | By_identity ({ slot = Some k; _ }, target) -> [ From_slot (min k target) ]
  | By_identity ({ species = Some s; _ }, target) ->
      [ From_species s; From_slot target ]
  | By_identity ({ species = None; slot = None; _ }, _) -> [ Unknown ]

(* Members named by slot leave together; one named by species only is the last
   of its kind the PC finds, so the first of it may be the one. *)
let of_identities (ids : R.identity list) =
  let slots = List.filter_map (fun (i : R.identity) -> i.slot) ids in
  let others = List.filter (fun (i : R.identity) -> i.slot = None) ids in
  let by_species (i : R.identity) =
    match i.species with Some s -> From_species s | None -> Unknown
  in
  Removes slots :: List.map by_species others

let of_deposit : R.deposit -> change list = function
  | Members species | Any_present species ->
      List.map (fun s -> From_species s) species
  | Identified ids -> of_identities ids
  | Holding_no_mail -> [ Unknown ]

let of_request : R.t -> change list = function
  | Use_item { on = Some m; _ } -> [ of_member m ]
  | Party_swap swap -> of_swap swap
  | Ingame_trade { offer; _ } -> [ From_species offer ]
  | Pc_deposit (d, _) -> of_deposit d
  | Spin_for_encounter _ -> [ Battles ]
  | Use_item { on = None; _ }
  | Mart _ | Mart_sell _ | Give_bag_item _ | Buy_coins _ | Redeem_prize_mon _
  | Cut_tree _ | Surf | Verify_mail_glitch _ | Pc_withdraw _ | Pick_up_item _
  | Read_caught _ | Register_item _ | Heal_party _ | Wait_free_control ->
      [ Keeps ]

let option_slot options =
  Option.value ~default:default_option_slot (Run_options.int options "slot")

let of_named ~options action args =
  if List.mem action keeping_actions then [ Keeps ]
  else if List.mem_assoc action A.Action_args.field_move_users then [ Keeps ]
  else if List.mem action option_slot_actions then
    [ From_slot (option_slot options) ]
  else if List.mem action battle_actions then [ Battles ]
  else if action = "evolve_tyrogue" then
    [ From_species A.Tyrogue_evolution.tyrogue ]
  else if action = A.Daycare_leave.name then
    match A.Daycare_leave.decode args with
    | Ok species -> List.map (fun s -> From_species s) species
    | Error _ -> [ Unknown ]
  else if List.mem action R.names then
    match R.decode A.Mart_plan.empty action args with
    | Ok request -> of_request request
    | Error _ -> [ Unknown ]
  else [ Unknown ]

let fights ~fight_wild ~fight_trainers =
  if fight_wild || fight_trainers then Battles else Keeps

let of_pokemon_action : Pa.t -> change = function
  | Route { fight_wild; fight_trainers; _ } ->
      fights ~fight_wild ~fight_trainers
  | Legs { fight_wild; _ } -> fights ~fight_wild ~fight_trainers:false
  | Ready _ | Step _ | Heal | Shop _ | Game_settings -> Keeps
  | Battle _ | Train _ -> Battles
  | New_game -> Unknown

(* An event that may not have run: an exact change only bounds what moved. *)
let maybe = function
  | Removes [] -> Keeps
  | Removes slots -> From_slot (List.fold_left min max_int slots)
  | Swaps (a, b) -> From_slot (min a b)
  | (Keeps | Battles | From_slot _ | From_species _ | Unknown) as c -> c

let rec exact_changes ~options (e : P.event) =
  match (e.kind, e.way) with
  | Named_action args, Some action -> of_named ~options action args
  | Named_action _, None -> [ Unknown ]
  | Game action, _ -> [ of_pokemon_action action ]
  | (Talk | Answer _ | Save), _ -> [ Keeps ]
  (* A scene may hold a battle the plan does not name. *)
  | Scene, _ -> [ Battles ]
  | Branch { then_; else_; _ }, _ ->
      List.map maybe (List.concat_map (of_event ~options) (then_ @ else_))

and of_event ~options (e : P.event) =
  let changes = exact_changes ~options e in
  if e.skip_if = [] then changes else List.map maybe changes

let renumber members =
  List.mapi (fun i (m : Room_policy.member) -> { m with slot = i + 1 }) members

(* The members before the first one [stops] holds for. *)
let until stops members =
  let rec go acc = function
    | m :: rest when not (stops m) -> go (m :: acc) rest
    | _ -> List.rev acc
  in
  go [] members

let swap members a b =
  let n = List.length members in
  if a = b then members
  else if a <= n && b <= n then
    let at k = List.nth members (k - 1) in
    renumber
      (List.mapi
         (fun i m -> if i + 1 = a then at b else if i + 1 = b then at a else m)
         members)
  else until (fun (m : Room_policy.member) -> m.slot >= min a b) members

let apply members = function
  | Keeps -> members
  | Battles ->
      until
        (fun (m : Room_policy.member) -> m.level <> Some maximum_level)
        members
  | Removes slots ->
      renumber
        (List.filter
           (fun (m : Room_policy.member) -> not (List.mem m.slot slots))
           members)
  | Swaps (a, b) -> swap members a b
  | From_slot k -> until (fun (m : Room_policy.member) -> m.slot >= k) members
  | From_species s ->
      until (fun (m : Room_policy.member) -> m.species = s) members
  | Unknown -> []

let after_plan ~options (plan : P.t) members =
  List.fold_left
    (fun members e -> List.fold_left apply members (of_event ~options e))
    members plan.checkpoint.events

let shows_on_menu = function
  | Keeps | Battles | Removes _ | Swaps _ -> true
  | From_slot _ | From_species _ | Unknown -> false

let move_changes_show ~options (plan : P.t) =
  List.for_all
    (fun e -> List.for_all shows_on_menu (of_event ~options e))
    plan.checkpoint.events
