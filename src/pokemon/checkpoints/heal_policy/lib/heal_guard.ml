(* Differs from the C++ rows: row 3 attacks after two heals whatever the
   foe's bar did, with no Full Restore escape (no foe HP read); row 7 compares
   the heal with the last measured hit, not move-data hits, with no budget, no
   Full Restore fallback and no smallest-medicine pick (the rule names its
   item); row 1 (a finishing hit) is not ported. The "actual gain exceeds the
   hit" test is policy B's rule 3. *)

type turn = Healed | Attacked

type view = {
  hp : float;
  max_hp : float;
  last_hit : float option;
  recent : turn list;
  heal : float option;
}

type decision = Heal of string | Attack of string

let most_heals_in_a_row = 2

let rec heals_in_a_row = function
  | Healed :: rest -> 1 + heals_in_a_row rest
  | Attacked :: _ | [] -> 0

(* Policy B: the heal's actual gain, at most the HP missing, must beat the
   hit, or the heal only trades with the hit. A gain over the hit lifts HP above
   it too (League row 7's other half). *)
let outpaces v ~hit ~heal =
  let gain = Float.min heal (v.max_hp -. v.hp) in
  if gain > hit then
    Heal (Printf.sprintf "heal %.2f outpaces the last hit %.2f" gain hit)
  else
    Attack
      (Printf.sprintf
         "attack: heal %.2f (HP %.2f of %.2f) does not outpace the last hit \
          %.2f"
         gain v.hp v.max_hp hit)

let decide v =
  let streak = heals_in_a_row v.recent in
  if streak >= most_heals_in_a_row then
    Attack
      (Printf.sprintf "attack: %d medicine turns in a row, never a third" streak)
  else
    match (v.last_hit, v.heal) with
    | Some hit, Some heal when heal > 0. -> outpaces v ~hit ~heal
    | None, _ -> Heal "no hit measured yet"
    | Some _, _ -> Heal "the medicine's heal not measured yet"

let applies_to (r : Heal_rule.t) =
  match r.trigger with Hp_yellow | Hp_below -> true | Poisoned -> false
