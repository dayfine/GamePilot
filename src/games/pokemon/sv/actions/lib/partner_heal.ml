(* The left battler keeps attacking and its own heal rules; a battler the left
   battler heals this turn is not counted, its card still showing the HP before
   the turn plays. The item goes on its battler only once the party column's
   cursor reads on it ({!Battle_bag_use.use_item}'s [check_target]); not read,
   the Bag is backed out of and the rule tried again at the next menu. *)

module T = Heal_policy.Heal_tally

(* A rule whose item could not be used is tried again at the next menu, and
   dropped at its [max_failed_uses]th failure, as {!Trainer_battle}'s. *)
let max_failed_uses = 2

type state = {
  mutable tally : T.t;
  mutable failures : (int * int) list;
  mutable pending : (int * int) option;  (** rule, party slot *)
  mutable left_healing : bool;
}

let slot_name = function 0 -> "the left battler" | _ -> "the partner"

(* The battlers whose bar reads, the left one unless it heals this turn. *)
let candidates s =
  let left = if s.left_healing then None else Settled_hp_bar.read () in
  List.filter_map
    (fun (slot, hp) -> Option.map (fun hp -> (slot, hp)) hp)
    [ (0, left); (1, Settled_hp_bar.read_partner ()) ]

let lowest = function
  | [] -> None
  | c :: rest ->
      Some (List.fold_left (fun a b -> if snd b < snd a then b else a) c rest)

(* The rule due for the lowest battler, if any: (rule, party slot). *)
let rule_for s (slot, hp) =
  Option.map
    (fun i -> (i, slot, hp))
    (T.pick ~hp_fraction:hp s.tally ~poisoned:false ~hp_low:false)

let due ~log s =
  let found = Option.bind (lowest (candidates s)) (rule_for s) in
  Option.iter
    (fun (i, slot, hp) ->
      log
        (Printf.sprintf
           "SV battle: the partner's menu: heal rule %s on %s (HP %.0f%%)"
           (T.describe s.tally i) (slot_name slot) (hp *. 100.)))
    found;
  s.pending <- Option.map (fun (i, slot, _) -> (i, slot)) found;
  Option.is_some s.pending

let failed ~log s i =
  let n = 1 + Option.value ~default:0 (List.assoc_opt i s.failures) in
  s.failures <- (i, n) :: List.remove_assoc i s.failures;
  log
    (Printf.sprintf "SV battle: partner heal rule %s failed (%d of %d)"
       (T.describe s.tally i) n max_failed_uses);
  if n >= max_failed_uses then s.tally <- T.drop s.tally i

(* Rule [i]'s item on [slot], its target checked. Reported as a heal either
   way, as {!Trainer_battle}'s rules: a failed use is backed out of to the
   partner's menu, which reads the rules again. *)
let use ~log ~use_kind ~turn s (i, slot) =
  let on_slot = Some slot in
  let used =
    match T.item s.tally i with
    | Row row ->
        Battle_bag_use.use_item ~check_target:true ~log
          { pocket = (); row; on_slot }
    | Kind kind -> use_kind ~on_slot kind
  in
  if used then (
    s.tally <- T.used s.tally i;
    Double_turn.acted_then_watch turn)
  else failed ~log s i;
  true

let wrap ~log ~turn ~rules ~use_kind
    (steps : unit Pokemon_battle.Battle.game_steps) =
  let s =
    {
      tally = T.make rules;
      failures = [];
      pending = None;
      left_healing = false;
    }
  in
  let partner () = Double_turn.position turn = Double_turn.Partner in
  let active_hp_low () =
    if partner () then due ~log s
    else
      let low = steps.active_hp_low () in
      s.left_healing <- low;
      low
  in
  let use_item item =
    match s.pending with
    | Some due when partner () ->
        s.pending <- None;
        use ~log ~use_kind ~turn s due
    | Some _ | None -> steps.use_item item
  in
  if rules = [] then steps else { steps with active_hp_low; use_item }

let probes ~picture =
  Sv_readers.Battle_hp.bar_probes ~picture
  @ Sv_readers.Battle_hp.partner_bar_probes ~picture
  @ Sv_readers.Battle_bag.probes ~picture
  @ Sv_readers.Battle_bag.party_cursor_probes ~picture
