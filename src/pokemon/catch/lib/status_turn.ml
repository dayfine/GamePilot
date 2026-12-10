type t = { fallback : bool; slot : int; move_slot : int; foe_hp : float option }
type verdict = Landed | Missed | Hurt_foe | Unread

let hurt_drop = 0.04

let hurt turn (state : Catch_state.t) =
  match (turn.foe_hp, state.foe_hp_ratio) with
  | Some before, Some after -> before -. after > hurt_drop
  | _ -> false

let verdict turn (state : Catch_state.t) =
  match state.foe_status with
  | None -> Unread
  | Some status when Catch_state.is_statused status -> Landed
  | Some _ -> if hurt turn state then Hurt_foe else Missed

let of_move ~fallback (state : Catch_state.t) move_slot =
  Some
    {
      fallback;
      slot = state.active_slot;
      move_slot;
      foe_hp = state.foe_hp_ratio;
    }

type misses = { main : int; fallback : int }

let no_misses = { main = 0; fallback = 0 }

type scored = { misses : misses; move_out : (int * int) option }

let set (turn : t) misses n =
  if turn.fallback then { misses with fallback = n }
  else { misses with main = n }

let missed ~log (turn : t) misses =
  let n = (if turn.fallback then misses.fallback else misses.main) + 1 in
  log
    (Printf.sprintf "Status move left the foe without a status (%d in a row)" n);
  set turn misses n

let hurt_foe ~log (turn : t) misses =
  log
    (Printf.sprintf
       "Status move %d of slot %d hurt the foe: slot %d is not on the field or \
        that is not its status move; given up"
       turn.move_slot turn.slot turn.slot);
  { misses; move_out = Some (turn.slot, turn.move_slot) }

let score ~log last state misses =
  match last with
  | None -> { misses; move_out = None }
  | Some turn -> (
      match verdict turn state with
      | Unread -> { misses; move_out = None }
      | Landed -> { misses = set turn misses 0; move_out = None }
      | Missed -> { misses = missed ~log turn misses; move_out = None }
      | Hurt_foe -> hurt_foe ~log turn misses)
