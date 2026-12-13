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

let of_request (e : P.event) : R.t -> step = function
  | Pc_deposit (Members [ species ], Some target) -> Deposits (species, target)
  | Pc_deposit _ -> Changes_box (e.id ^ ": a pc_deposit with no single \"to\"")
  | Pc_withdraw _ -> Changes_box (e.id ^ ": pc_withdraw")
  | Redeem_prize_mon _ -> Joins { rng = false }
  | _ -> Keeps_boxes

(* A change the party cache cannot follow, or one that may turn a member into
   another species (an item used on it, an evolution): the census's party rows
   cannot stand for the party after it. *)
let party_unknown ~options (e : P.event) =
  List.exists
    (function
      | Party_effects.Keeps | Battles | Removes _ | Swaps _ -> false
      | From_slot _ | From_species _ | Unknown -> true)
    (Party_effects.of_event ~options e)

let step_of ~options (e : P.event) =
  match (e.kind, e.way) with
  | Named_action _, Some action when List.mem action joins ->
      Joins { rng = List.mem action rng_catches }
  | Named_action args, Some action when List.mem action R.names -> (
      match R.decode ~options Frlg_actions.Mart_plan.empty action args with
      | Ok request -> of_request e request
      | Error cause -> Changes_box (e.id ^ ": " ^ cause.code))
  | _ when party_unknown ~options e ->
      Changes_box (e.id ^ ": may change the boxes or the party")
  | _ -> Keeps_boxes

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
