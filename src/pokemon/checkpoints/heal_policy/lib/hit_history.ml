(* A turn's HP change is measured from one action menu to the next: after an
   attack it is the foe's hit ([last_hit], never below 0); after a heal it is
   the heal less the foe's hit, so a rule's heal is taken as its last heal
   turn's change plus the last hit measured (a guess: the foe's hits are taken
   to stay alike). The heal is then more than the hit exactly when that heal
   turn left HP higher than it found it. A heal that filled the bar measures
   low, which only makes the guard attack sooner. GamePilot's own: the fork's
   FRLG policy reads the foe's hits from move data ({!Heal_guard}). *)

type action = Heal of int | Attack

type t = {
  last_hp : float option;
  pending : action option;
  last_hit : float option;
  nets : (int * float) list;
  recent : Heal_guard.turn list;
}

let start =
  { last_hp = None; pending = None; last_hit = None; nets = []; recent = [] }

let acted t action = { t with pending = Some action }
let lead_changed _ = start

(* The turn [action], [before] and [after] its HP when both were read. *)
let measured t action ~before ~after =
  match action with
  | Attack -> { t with last_hit = Some (Float.max 0. (before -. after)) }
  | Heal i ->
      { t with nets = (i, after -. before) :: List.remove_assoc i t.nets }

let turn_of = function Heal _ -> Heal_guard.Healed | Attack -> Attacked

let menu t ~hp =
  let t =
    match (t.pending, t.last_hp, hp) with
    | None, _, _ -> t
    | Some action, Some before, Some after ->
        let t = measured t action ~before ~after in
        { t with recent = turn_of action :: t.recent }
    | Some action, _, _ -> { t with recent = turn_of action :: t.recent }
  in
  let last_hp = match hp with Some _ -> hp | None -> t.last_hp in
  { t with pending = None; last_hp }

let view t ~rule ~hp ~max_hp : Heal_guard.view =
  {
    hp;
    max_hp;
    last_hit = t.last_hit;
    recent = t.recent;
    heal =
      (match (List.assoc_opt rule t.nets, t.last_hit) with
      | Some net, Some hit -> Some (net +. hit)
      | _ -> None);
  }
