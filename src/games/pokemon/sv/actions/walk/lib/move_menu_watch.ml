(* The tries also restart when the menu goes, not only at the battle menu:
   an A left over from one turn's move menu can take the next turn's Fight
   before the battle menu is read. *)

type t = {
  first : int option;
  steers : int;
  cursor : (int * float) option;
  refused : int list;
  downs : int;
  seen : float;
}

type step = Press_a | Next_slot | All_refused | Up_to_first | Down_to_first

let gap_ms = 2_000
let refuse_ms = 2_000
let slots = Sv_rules.Action.move_slot_count

let start ~first =
  { first; steers = 0; cursor = None; refused = []; downs = 0; seen = 0. }

let restart t = start ~first:t.first

let menu_gone t ~now =
  if now -. t.seen >= float_of_int gap_ms then
    { (restart t) with seen = t.seen }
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

(* Toward [first] while it is not refused, at most [slots] presses: a lead
   with fewer moves than [first + 1] wraps round and never reaches it. The
   cursor's A time is dropped: an A on [first] read on an earlier frame (the
   battle's opening flash read as the menu) would refuse it on sight once
   the cursor is back on it. *)
let steer t slot =
  match t.first with
  | Some first
    when slot <> first && (not (List.mem first t.refused)) && t.steers < slots
    ->
      let step = if slot < first then Down_to_first else Up_to_first in
      Some (step, { t with steers = t.steers + 1; cursor = None })
  | _ -> None

let on_slot t ~now slot =
  match t.cursor with
  | Some (s, since) when s = slot && now -. since >= float_of_int refuse_ms ->
      refuse t slot
  | Some (s, _) when s = slot -> (Press_a, t)
  | _ -> (Press_a, { t with cursor = Some (slot, now) })

(* The cursor below [first] once [first] is refused: Down from slot 3
   wrapped round. The slots below [first] are kept for other fights, so
   nothing is left. *)
let wrapped_below_first t slot =
  match t.first with
  | Some first -> slot < first && List.mem first t.refused
  | None -> false

let on_menu t ~now slot =
  if wrapped_below_first t slot then (All_refused, t)
  else if List.mem slot t.refused then on_refused t
  else match steer t slot with Some s -> s | None -> on_slot t ~now slot

let step t ~now ~move =
  match move with
  | None -> (None, menu_gone t ~now)
  | Some slot ->
      let next, t = on_menu { t with seen = now } ~now slot in
      (Some next, t)

let refused t = t.refused
