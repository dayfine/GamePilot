module P = Pokemon_engine.Plan
module R = Frlg_actions.Action_requests

let ( let* ) = Result.bind

type deposit = {
  species : string;
  target : Frlg_actions.Deposit_target.t;
  shiny : bool option;
  caught : bool;
}

(* Catch actions that hunt a shiny by the RNG. *)
let rng_catches =
  [ "wild_rng"; "static_rng"; "roamer_catch"; "gift_rng"; "egg_rng" ]

(* Actions that add a member to the party, or to a box when it is full. *)
let joins = [ "capture"; "revive_fossil" ] @ rng_catches

type withdrawal = {
  species : string;
  from : Frlg_actions.Living_dex_plan.slot option;
}

type step =
  | Joins of { rng : bool }
  | Deposits of string * Frlg_actions.Deposit_target.t
  | Withdraws of withdrawal list
  | Evolves_catch of { evolves : bool }
  | Changes_box of string
  | Keeps_boxes

(* Named actions, beside the requests ({!R.t}) and the catches, known to put no
   Pokémon in a box: travel, field moves, saves, reads and menus, and battles
   that catch nothing. Any action not named here may. *)
let box_neutral_actions =
  [
    "fly";
    "ferry";
    "lift_floor";
    "safari_retire";
    "surf_legs";
    "scripted_walk";
    "push_boulder";
    "surf_off";
    "thin_ice_drop";
    "cut_from_party";
    "waterfall";
    "save_game";
    "check_party_marks";
    "check_box_slot";
    "move_item_to_top";
    "close_trainer_card";
    "talk_check";
    "grind";
    "grind_check";
    "register_bike";
    "ride_bike";
    "center_enter";
    "center_exit";
    Frlg_actions.Daycare_collect_egg.name;
    Frlg_actions.Daycare_decline_egg.name;
    Frlg_actions.Daycare_hatch_egg.name;
  ]

(* Actions that move a member between the party and a Day Care: no box sees
   it, and {!party_moves} says who. *)
let daycare_actions =
  [ Frlg_actions.Daycare_leave.name; Frlg_actions.Daycare_take.name ]

let party_swap = "party_swap"

(* A party_swap the census can follow: two slots, or a species to a slot. *)
let known_swap ~options args =
  match R.decode ~options Frlg_actions.Mart_plan.empty party_swap args with
  | Ok (Party_swap (Slots (a, b))) -> Some (`Slots (a, b))
  | Ok (Party_swap (By_species (s, slot))) -> Some (`Species (s, slot))
  | _ -> None

(* Whether the event makes a party move {!party_moves} lists. *)
let rec moves_party ~options (e : P.event) =
  match (e.kind, e.way) with
  | Branch { then_; else_; _ }, _ ->
      List.exists (moves_party ~options) (then_ @ else_)
  | Named_action args, Some action when action = party_swap ->
      known_swap ~options args <> None
  | Named_action _, Some action -> List.mem action daycare_actions
  | _ -> false

(* A withdraw's named slots, each with the species taken from it
   ([pc_withdraw]'s args pair them one to one). *)
let rec from_slots species slots =
  match (species, slots) with
  | s :: ss, slot :: rest ->
      { species = s; from = Some slot } :: from_slots ss rest
  | _ -> []

let of_request (e : P.event) : R.t -> step = function
  | Pc_deposit (_, Some (Box box)) ->
      Changes_box
        (Printf.sprintf "%s: a pc_deposit to Box %d's first empty slot" e.id box)
  | Pc_deposit (Members [ species ], Some target) -> Deposits (species, target)
  | Pc_deposit _ -> Changes_box (e.id ^ ": a pc_deposit with no single \"to\"")
  | Pc_withdraw { slots = _ :: _ as slots; picks; _ } ->
      Withdraws (from_slots (Frlg_actions.Pc_withdraw_steps.named picks) slots)
  | Pc_withdraw { picks = [ { species = Some species; _ } ]; _ } ->
      Withdraws [ { species; from = None } ]
  | Pc_withdraw _ -> Changes_box (e.id ^ ": a pc_withdraw of no single species")
  | Ingame_trade _ -> Changes_box (e.id ^ ": an in-game trade")
  | Redeem_prize_mon _ -> Joins { rng = false }
  | Mart _ | Use_item _ | Give_bag_item _ | Party_swap _ | Mart_sell _
  | Buy_coins _ | Spin_for_encounter _ | Cut_tree _ | Surf
  | Verify_mail_glitch _ | Pick_up_item _ | Read_caught _ | Register_item _
  | Heal_party _ ->
      Keeps_boxes

let of_pokemon_action (e : P.event) : Pokemon_engine.Pokemon_action.t -> step =
  function
  | New_game -> Changes_box (e.id ^ ": a new game")
  | Game_settings | Route _ | Ready _ | Legs _ | Step _ | Battle _ | Train _
  | Heal | Shop _ ->
      Keeps_boxes

let keeps_boxes_actions = box_neutral_actions @ daycare_actions
let evolve_catch = "evolve_catch"

(* The catch evolved where it stands in the party, or kept as caught without
   --options evolve. Its deposit names the stage it became. *)
let of_evolve_catch ~options (e : P.event) =
  match Frlg_actions.Evolve_catch.of_options options with
  | Ok steps -> Evolves_catch { evolves = steps <> [] }
  | Error why -> Changes_box (e.id ^ ": " ^ why)

let of_named ~options (e : P.event) args = function
  | Some action when action = evolve_catch -> of_evolve_catch ~options e
  | Some action when List.mem action joins ->
      Joins { rng = List.mem action rng_catches }
  | Some action when List.mem action R.names -> (
      match R.decode ~options Frlg_actions.Mart_plan.empty action args with
      | Ok request -> of_request e request
      | Error cause -> Changes_box (e.id ^ ": " ^ cause.code))
  | Some action when List.mem action keeps_boxes_actions -> Keeps_boxes
  | Some action -> Changes_box (e.id ^ ": " ^ action ^ " may fill a box slot")
  | None -> Changes_box (e.id ^ ": a game action with no name")

(* A change the party cache cannot follow, or one that may turn a member into
   another species (an item used on it, an evolution): the census's party rows
   cannot stand for the party after it. *)
let party_unknown ~options (e : P.event) =
  List.exists
    (function
      | Party_effects.Keeps | Battles | Removes _ | Swaps _ -> false
      | From_slot _ | From_species _ | Unknown -> true)
    (Party_effects.of_event ~options e)

(* What the event does to the boxes, by an allow-list: only kinds known to put
   no Pokémon in a box keep them (walks, travel, field moves, battles that
   catch nothing, shops, heals, saves, menus, talks and scenes: a gift comes
   through its own action, never a bare talk). An in-game trade, a withdraw, a deposit with no
   single "to" or to a box's first empty slot, or an action not on the list
   may change any slot. *)
let rec box_step ~options (e : P.event) =
  match e.kind with
  | Branch { then_; else_; _ } ->
      if List.for_all (fun e -> step_of ~options e = Keeps_boxes) (then_ @ else_)
      then Keeps_boxes
      else Changes_box (e.id ^ ": a branch that may change the boxes")
  | Named_action args -> of_named ~options e args e.way
  | Game action -> of_pokemon_action e action
  | Save | Talk | Answer _ | Scene -> Keeps_boxes

and step_of ~options (e : P.event) =
  match (box_step ~options e, e.kind) with
  | Keeps_boxes, Branch _ -> Keeps_boxes
  (* Its party change is {!party_moves}'s, which the census follows. *)
  | Keeps_boxes, Named_action _ when moves_party ~options e -> Keeps_boxes
  | Keeps_boxes, _ when party_unknown ~options e ->
      Changes_box (e.id ^ ": may change the party")
  | step, _ -> step

type walk = {
  pending : bool list;
  withdrawals : withdrawal list;
  deposits : deposit list;
}

let deposited (w : walk) species target =
  let shiny, caught, pending =
    match w.pending with
    | true :: rest -> (Some true, true, rest)
    | false :: rest -> (None, true, rest)
    | [] -> (None, false, [])
  in
  {
    w with
    pending;
    deposits = { species; target; shiny; caught } :: w.deposits;
  }

(* A withdraw after a deposit could take the member just stored: the census
   applies the withdrawals first, so it only follows them before. *)
let withdrawn (w : walk) (e : P.event) taken =
  if w.deposits <> [] then Error (e.id ^ ": a pc_withdraw after a deposit")
  else Ok { w with withdrawals = List.rev_append taken w.withdrawals }

let next (w : walk) (e : P.event) step =
  let skipped = e.skip_if <> [] in
  match step with
  | Keeps_boxes -> Ok w
  | (Joins _ | Deposits _ | Withdraws _ | Evolves_catch _ | Changes_box _)
    when skipped ->
      Error (e.id ^ ": may be skipped (skip_if)")
  | Changes_box why -> Error why
  (* A member the party held before is a row of the census, which would still
     show it unevolved. *)
  | Evolves_catch { evolves = true } when w.pending = [] ->
      Error (e.id ^ ": evolves a member the plan did not catch")
  | Evolves_catch _ -> Ok w
  | Joins { rng } -> Ok { w with pending = rng :: w.pending }
  | Withdraws taken -> withdrawn w e taken
  | Deposits (species, target) -> Ok (deposited w species target)

type party_move =
  | Leaves of string list
  | Takes of string
  | Swaps of int * int
  | Swaps_to of string * int

let move_of_args ~options args = function
  | Some action when action = party_swap -> (
      match known_swap ~options args with
      | Some (`Slots (a, b)) -> Ok [ Swaps (a, b) ]
      | Some (`Species (s, slot)) -> Ok [ Swaps_to (s, slot) ]
      | None -> Error "a party_swap the census cannot follow")
  | Some action when action = Frlg_actions.Daycare_leave.name ->
      Result.map
        (fun s -> [ Leaves s ])
        (Frlg_actions.Daycare_leave.decode args)
  | Some action when action = Frlg_actions.Daycare_take.name ->
      Result.map
        (fun (a : Frlg_actions.Daycare_take.args) -> [ Takes a.species ])
        (Frlg_actions.Daycare_take.decode args)
  | _ -> Ok []

let move_of_event ~options (e : P.event) =
  match e.kind with
  | _ when not (moves_party ~options e) -> Ok []
  | Branch _ -> Error (e.id ^ ": a party move in a branch")
  | _ when e.skip_if <> [] ->
      Error (e.id ^ ": a party move that may be skipped (skip_if)")
  | Named_action args ->
      Result.map_error
        (fun m -> e.id ^ ": " ^ m)
        (move_of_args ~options args e.way)
  | _ -> Ok []

let swaps_slots = function Swaps _ | Swaps_to _ -> true | _ -> false

(* The census applies the party moves after the withdrawals and deposits: a
   swap by slot is only followed when none of those comes after it. *)
let box_move_after (moves : party_move list) (e : P.event) =
  List.exists swaps_slots moves
  && List.mem e.way [ Some "pc_deposit"; Some "pc_withdraw" ]

let party_moves ~options (plan : P.t) =
  List.fold_left
    (fun acc e ->
      let* acc = acc in
      if box_move_after acc e then
        Error (e.id ^ ": a PC move after a party swap")
      else
        let* moves = move_of_event ~options e in
        Ok (acc @ moves))
    (Ok []) plan.checkpoint.events

type changes = { withdrawals : withdrawal list; deposits : deposit list }

let none = { withdrawals = []; deposits = [] }

let of_plan ~options (plan : P.t) =
  let* w =
    List.fold_left
      (fun w e ->
        let* w = w in
        next w e (step_of ~options e))
      (Ok { pending = []; withdrawals = []; deposits = [] })
      plan.checkpoint.events
  in
  if w.pending <> [] then
    Error "a catch the plan does not deposit (a full party sends it to a box)"
  else
    Ok { withdrawals = List.rev w.withdrawals; deposits = List.rev w.deposits }
