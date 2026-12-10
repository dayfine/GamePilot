(* The tries also restart when the menu goes, not only at the battle menu:
   an A left over from one turn's move menu can take the next turn's Fight
   before the battle menu is read. *)

type t = {
  cursor : (int * float) option;
  refused : int list;
  downs : int;
  seen : float;
}

type step = Press_a | Next_slot | All_refused

let gap_ms = 2_000
let refuse_ms = 2_000
let slots = 4
let empty = { cursor = None; refused = []; downs = 0; seen = 0. }

let menu_gone t ~now =
  if now -. t.seen >= float_of_int gap_ms then { empty with seen = t.seen }
  else t

(* Down onto a slot already refused: a lead with fewer than 4 moves wraps
   round, so [slots] Downs without a new slot mean nothing is left. *)
let on_refused t =
  if t.downs >= slots then (All_refused, t)
  else (Next_slot, { t with downs = t.downs + 1 })

let refuse t slot =
  let refused = slot :: t.refused in
  if List.length refused >= slots then (All_refused, { t with refused })
  else (Next_slot, { t with cursor = None; refused; downs = 1 })

let on_slot t ~now slot =
  match t.cursor with
  | Some (s, since) when s = slot && now -. since >= float_of_int refuse_ms ->
      refuse t slot
  | Some (s, _) when s = slot -> (Press_a, t)
  | _ -> (Press_a, { t with cursor = Some (slot, now) })

let step t ~now ~move =
  match move with
  | None -> (None, menu_gone t ~now)
  | Some slot ->
      let t = { t with seen = now } in
      let next, t =
        if List.mem slot t.refused then on_refused t else on_slot t ~now slot
      in
      (Some next, t)

let refused t = t.refused
