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

type step =
  | Joins of { rng : bool }
  | Deposits of string * Frlg_actions.Deposit_target.t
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
  ]

(* Actions that move a member between the party and a Day Care: no box sees
   it, and {!daycare_moves} says who. *)
let daycare_actions =
  [ Frlg_actions.Daycare_leave.name; Frlg_actions.Daycare_take.name ]

let rec moves_daycare (e : P.event) =
  match (e.kind, e.way) with
  | Branch { then_; else_; _ }, _ -> List.exists moves_daycare (then_ @ else_)
  | Named_action _, Some action -> List.mem action daycare_actions
  | _ -> false

let of_request (e : P.event) : R.t -> step = function
  | Pc_deposit (Members [ species ], Some target) -> Deposits (species, target)
  | Pc_deposit _ -> Changes_box (e.id ^ ": a pc_deposit with no single \"to\"")
  | Pc_withdraw _ -> Changes_box (e.id ^ ": pc_withdraw")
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

let of_named ~options (e : P.event) args = function
  | Some action when List.mem action joins ->
      Joins { rng = List.mem action rng_catches }
  | Some action when List.mem action R.names -> (
      match R.decode ~options Frlg_actions.Mart_plan.empty action args with
      | Ok request -> of_request e request
      | Error cause -> Changes_box (e.id ^ ": " ^ cause.code))
  | Some action
    when List.mem action box_neutral_actions || List.mem action daycare_actions
    ->
      Keeps_boxes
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
   single "to" or an action not on the list may change any slot. *)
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
  (* Its party change is {!daycare_moves}'s, which the census follows. *)
  | Keeps_boxes, Named_action _ when moves_daycare e -> Keeps_boxes
  | Keeps_boxes, _ when party_unknown ~options e ->
      Changes_box (e.id ^ ": may change the party")
  | step, _ -> step

type walk = { pending : bool list; deposits : deposit list }

let next (w : walk) (e : P.event) step =
  let skipped = e.skip_if <> [] in
  match step with
  | Keeps_boxes -> Ok w
  | (Joins _ | Deposits _ | Changes_box _) when skipped ->
      Error (e.id ^ ": may be skipped (skip_if)")
  | Changes_box why -> Error why
  | Joins { rng } -> Ok { w with pending = rng :: w.pending }
  | Deposits (species, target) ->
      let shiny, caught, pending =
        match w.pending with
        | true :: rest -> (Some true, true, rest)
        | false :: rest -> (None, true, rest)
        | [] -> (None, false, [])
      in
      Ok
        { pending; deposits = { species; target; shiny; caught } :: w.deposits }

type daycare = Leaves of string list | Takes of string

let daycare_of_args args = function
  | Some action when action = Frlg_actions.Daycare_leave.name ->
      Result.map
        (fun s -> [ Leaves s ])
        (Frlg_actions.Daycare_leave.decode args)
  | Some action when action = Frlg_actions.Daycare_take.name ->
      Result.map (fun s -> [ Takes s ]) (Frlg_actions.Daycare_take.decode args)
  | _ -> Ok []

let daycare_of_event (e : P.event) =
  match e.kind with
  | _ when not (moves_daycare e) -> Ok []
  | Branch _ -> Error (e.id ^ ": a Day Care move in a branch")
  | _ when e.skip_if <> [] ->
      Error (e.id ^ ": a Day Care move that may be skipped (skip_if)")
  | Named_action args ->
      Result.map_error (fun m -> e.id ^ ": " ^ m) (daycare_of_args args e.way)
  | _ -> Ok []

let daycare_moves (plan : P.t) =
  List.fold_left
    (fun acc e ->
      let* acc = acc in
      let* moves = daycare_of_event e in
      Ok (acc @ moves))
    (Ok []) plan.checkpoint.events

let of_plan ~options (plan : P.t) =
  let* w =
    List.fold_left
      (fun w e ->
        let* w = w in
        next w e (step_of ~options e))
      (Ok { pending = []; deposits = [] })
      plan.checkpoint.events
  in
  if w.pending <> [] then
    Error "a catch the plan does not deposit (a full party sends it to a box)"
  else Ok (List.rev w.deposits)
