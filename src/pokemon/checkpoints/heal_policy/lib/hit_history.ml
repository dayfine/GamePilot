(* A turn's HP change runs from one action menu to the next: after an attack
   it is the foe's hit; after a heal, the heal less the hit. A rule's gain is
   that change plus the hit before it (or, with none, the first after), fixed
   then: the foe's hits are taken to stay alike. A gain of 0 or less is no
   measurement (a bar mid-slide, a hit far over the last), so the rule keeps
   its last gain, or has none and heals. A heal that filled the bar measures
   low, so the guard only attacks sooner. GamePilot's own: the fork's FRLG
   policy reads hits from move data ({!Heal_guard}). *)

type action = Heal of int | Attack

type t = {
  last_hp : float option;
  pending : action option;
  last_hit : float option;
  gains : (int * float) list;
  unresolved : (int * float) list;
  recent : Heal_guard.turn list;
}

let start =
  {
    last_hp = None;
    pending = None;
    last_hit = None;
    gains = [];
    unresolved = [];
    recent = [];
  }

let acted t action = { t with pending = Some action }
let lead_changed _ = start

(* Rule [i]'s gain, kept only when over 0; a gain of 0 or less leaves the
   rule's last one. *)
let keep_gain t i gain =
  if gain > 0. then { t with gains = (i, gain) :: List.remove_assoc i t.gains }
  else t

(* The heals measured before any hit, their gain fixed by [hit]. *)
let resolve t hit =
  List.fold_left
    (fun t (i, net) -> keep_gain t i (net +. hit))
    { t with unresolved = [] } (List.rev t.unresolved)

(* The turn [action], [before] and [after] its HP when both were read. *)
let measured t action ~before ~after =
  match action with
  | Attack ->
      let hit = Float.max 0. (before -. after) in
      resolve { t with last_hit = Some hit } hit
  | Heal i -> (
      let net = after -. before in
      match t.last_hit with
      | Some hit -> keep_gain t i (net +. hit)
      | None ->
          { t with unresolved = (i, net) :: List.remove_assoc i t.unresolved })

let turn_of = function Heal _ -> Heal_guard.Healed | Attack -> Attacked

(* An unread or non-positive HP (a standing lead at an action menu has HP > 0)
   measures nothing and clears the last one, so the next turn is not measured
   from a bad read or one two turns back. *)
let menu t ~hp =
  let hp =
    match hp with Some x when x > 0. -> Some x | Some _ | None -> None
  in
  let t =
    match (t.pending, t.last_hp, hp) with
    | None, _, _ -> t
    | Some action, Some before, Some after ->
        let t = measured t action ~before ~after in
        { t with recent = turn_of action :: t.recent }
    | Some action, _, _ -> { t with recent = turn_of action :: t.recent }
  in
  let last_hp =
    match (t.pending, hp) with None, None -> t.last_hp | _ -> hp
  in
  { t with pending = None; last_hp }

let view t ~rule ~hp ~max_hp : Heal_guard.view =
  {
    hp;
    max_hp;
    last_hit = t.last_hit;
    recent = t.recent;
    heal = List.assoc_opt rule t.gains;
  }
