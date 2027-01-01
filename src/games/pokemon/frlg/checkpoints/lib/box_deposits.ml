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

type change =
  | Withdrawn of withdrawal
  | Deposited of deposit
  | Moved of Party_moves.t
  | Emptied of int

type step =
  | Joins of { rng : bool }
  | Deposits of string * Frlg_actions.Deposit_target.t
  | Withdraws of withdrawal list
  | Evolves_catch of { evolves : bool }
  | Empties of int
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
    Frlg_actions.Living_dex_tour.action;
    "check_deposit_slot";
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
    Frlg_actions.Daycare_leave.name;
    Frlg_actions.Daycare_take.name;
  ]

(* A withdraw's named slots, each with the species taken from it
   ([pc_withdraw]'s args pair them one to one). *)
let rec from_slots species slots =
  match (species, slots) with
  | s :: ss, slot :: rest ->
      { species = s; from = Some slot } :: from_slots ss rest
  | _ -> []

let of_request (e : P.event) : R.t -> step = function
  | Pc_deposit (_, Some (Boxes _ as to_)) ->
      Changes_box
        (e.id ^ ": a pc_deposit" ^ Frlg_actions.Deposit_target.suffix (Some to_))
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
  | Heal_party _ | Wait_free_control ->
      Keeps_boxes

let of_pokemon_action (e : P.event) : Pokemon_engine.Pokemon_action.t -> step =
  function
  | New_game -> Changes_box (e.id ^ ": a new game")
  | Game_settings | Route _ | Ready _ | Legs _ | Step _ | Battle _ | Train _
  | Heal | Shop _ ->
      Keeps_boxes

let evolve_catch = "evolve_catch"

(* The catch evolved where it stands in the party, or kept as caught without
   --options evolve. Its deposit names the stage it became. *)
let of_evolve_catch ~options (e : P.event) =
  match Frlg_actions.Evolve_catch.of_options options with
  | Ok steps -> Evolves_catch { evolves = steps <> [] }
  | Error why -> Changes_box (e.id ^ ": " ^ why)

(* A wild_rng with "keep_plain" passes on a shiny or a plain catch, and the plan
   does not say which. *)
let may_be_plain args = Json_field.find "keep_plain" args = Some (`Bool true)

let of_join (e : P.event) args action =
  if action = "wild_rng" && may_be_plain args then
    Changes_box (e.id ^ ": the catch may be plain, not shiny (keep_plain)")
  else Joins { rng = List.mem action rng_catches }

let of_release_box ~options (e : P.event) args =
  match Frlg_actions.Release_box_args.decode ~options args with
  | Ok { box; _ } -> Empties box
  | Error cause -> Changes_box (e.id ^ ": " ^ cause.detail)

(* The actions whose own args or options say what they do to a box. *)
let own_steps =
  [
    (evolve_catch, fun ~options e _ -> of_evolve_catch ~options e);
    (Frlg_actions.Release_box_args.action, of_release_box);
  ]

let of_named ~options (e : P.event) args = function
  | Some action when List.mem_assoc action own_steps ->
      List.assoc action own_steps ~options e args
  | Some action when List.mem action joins -> of_join e args action
  | Some action when List.mem action R.names -> (
      match R.decode ~options Frlg_actions.Mart_plan.empty action args with
      | Ok request -> of_request e request
      | Error cause -> Changes_box (e.id ^ ": " ^ cause.code))
  | Some action when List.mem action box_neutral_actions -> Keeps_boxes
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
  (* Its party change is {!Party_moves}'s, which the census follows. *)
  | Keeps_boxes, Named_action _ when Party_moves.moves_party ~options e ->
      Keeps_boxes
  | Keeps_boxes, _ when party_unknown ~options e ->
      Changes_box (e.id ^ ": may change the party")
  | step, _ -> step

(* The plan so far: the catches in the party not stored yet (each whether by
   the RNG), the members brought into it (withdrawn or taken back) not stored
   yet, those of them stored while a catch waited, and the changes, last
   first. *)
type walk = {
  pending : bool list;
  brought : string list;
  beside_catch : string list;
  changes : change list;
}

let rec without species = function
  | [] -> []
  | s :: rest when s = species -> rest
  | s :: rest -> s :: without species rest

(* A member the plan brought into the party is not its catch; any other stored
   while a catch waits is. *)
let deposited (w : walk) species target =
  let is_brought = List.mem species w.brought in
  let shiny, caught, pending =
    match w.pending with
    | pending when is_brought -> (None, false, pending)
    | true :: rest -> (Some true, true, rest)
    | false :: rest -> (None, true, rest)
    | [] -> (None, false, [])
  in
  let beside =
    if is_brought then species :: w.beside_catch else w.beside_catch
  in
  {
    pending;
    brought = without species w.brought;
    beside_catch = (if pending = [] then [] else beside);
    changes = Deposited { species; target; shiny; caught } :: w.changes;
  }

(* The PC stores the last member of a species: with a catch and a member the
   plan brought both of it, which was stored first depends on the party's
   order, which the plan does not say. *)
let deposit_once (w : walk) (e : P.event) species target =
  let is_brought = List.mem species w.brought in
  if (not is_brought) && List.mem species w.beside_catch then
    Error (e.id ^ ": a catch and a member brought in are both " ^ species)
  else Ok (deposited w species target)

let withdrawn (w : walk) (taken : withdrawal list) =
  {
    w with
    brought = List.map (fun (t : withdrawal) -> t.species) taken @ w.brought;
    changes = List.rev_append (List.map (fun t -> Withdrawn t) taken) w.changes;
  }

let change_boxes (w : walk) (e : P.event) = function
  | Keeps_boxes -> Ok w
  | Changes_box why -> Error why
  (* A member the party held before is a row of the census, which would still
     show it unevolved. *)
  | Evolves_catch { evolves = true } when w.pending = [] ->
      Error (e.id ^ ": evolves a member the plan did not catch")
  | Evolves_catch _ -> Ok w
  | Joins { rng } -> Ok { w with pending = rng :: w.pending }
  | Withdraws taken -> Ok (withdrawn w taken)
  | Empties box -> Ok { w with changes = Emptied box :: w.changes }
  | Deposits (species, target) -> deposit_once w e species target

let next w (e : P.event) step =
  if e.skip_if <> [] && step <> Keeps_boxes then
    Error (e.id ^ ": may be skipped (skip_if)")
  else change_boxes w e step

let brought_after brought : Party_moves.t -> string list = function
  | Leaves species -> List.fold_left (Fun.flip without) brought species
  | Takes species -> species :: brought
  | Swaps _ | Swaps_to _ -> brought

(* The census has no row for a catch until it is stored, so a slot swapped
   while one is in the party may not be the row of that number. *)
let moved (w : walk) (e : P.event) moves =
  if w.pending <> [] && List.exists Party_moves.swaps_slots moves then
    Error (e.id ^ ": a party swap with a catch in the party")
  else
    Ok
      {
        w with
        brought = List.fold_left brought_after w.brought moves;
        changes = List.rev_append (List.map (fun m -> Moved m) moves) w.changes;
      }

let after_event ~options w e =
  let* w = next w e (step_of ~options e) in
  let* moves = Party_moves.of_event ~options e in
  moved w e moves

let of_plan ~options (plan : P.t) =
  let* w =
    List.fold_left
      (fun w e -> Result.bind w (fun w -> after_event ~options w e))
      (Ok { pending = []; brought = []; beside_catch = []; changes = [] })
      plan.checkpoint.events
  in
  if w.pending <> [] then
    Error "a catch the plan does not deposit (a full party sends it to a box)"
  else Ok (List.rev w.changes)
