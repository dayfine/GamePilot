(* Heal_policy.Heal_guard and Hit_history: the heal-loop guards (League rows 3
   and 7, policy B's HP rule) and the turns they read. *)

open OUnit2
open Matchers
open Heal_policy

let heals v =
  match Heal_guard.decide v with Heal _ -> true | Attack _ -> false

let heals_is expected = equal_to ~printer:string_of_bool expected

let view ?last_hit ?heal ?(recent = []) ~hp ~max_hp () : Heal_guard.view =
  { hp; max_hp; last_hit; recent; heal }

(* League row 3: two medicine turns in a row, the third is an attack. *)
let test_never_third_heal _ =
  assert_that
    (heals
       (view ~recent:[ Healed; Healed ] ~last_hit:10. ~heal:60. ~hp:20.
          ~max_hp:100. ()))
    (heals_is false)

(* One medicine turn, then an attack: the streak is over. *)
let test_streak_broken _ =
  assert_that
    (heals (view ~recent:[ Healed; Attacked; Healed ] ~hp:20. ~max_hp:100. ()))
    (heals_is true)

(* Kofu's Tera-Water Crabominable (Scarlet, 2026-12-09): Crabhammer takes
   about 80 of the lead's 136, a Super Potion heals 60: attack. *)
let test_hit_over_heal _ =
  assert_that
    (heals (view ~last_hit:80. ~heal:60. ~hp:50. ~max_hp:136. ()))
    (heals_is false)

(* A Super Potion's 60 over a hit of 30: heal. *)
let test_heal_outpaces _ =
  assert_that
    (heals (view ~last_hit:30. ~heal:60. ~hp:40. ~max_hp:136. ()))
    (heals_is true)

(* The heal is capped by the HP missing: 16 of the potion's 60 does not beat a
   hit of 30. *)
let test_capped_gain _ =
  assert_that
    (heals (view ~last_hit:30. ~heal:60. ~hp:120. ~max_hp:136. ()))
    (heals_is false)

(* A heal equal to the hit only trades with it. *)
let test_heal_equal_hit _ =
  assert_that
    (heals (view ~last_hit:60. ~heal:60. ~hp:40. ~max_hp:136. ()))
    (heals_is false)

(* No hit measured yet, or the medicine's heal unknown: heal, as before. *)
let test_unknown_heals _ =
  assert_that (heals (view ~heal:60. ~hp:40. ~max_hp:136. ())) (heals_is true);
  assert_that
    (heals (view ~last_hit:80. ~hp:40. ~max_hp:136. ()))
    (heals_is true)

(* A heal of 0 or less is no measurement of the medicine, so the guard lets
   it heal. *)
let test_no_gain_heals _ =
  assert_that
    (heals (view ~last_hit:0.27 ~heal:(-0.18) ~hp:0.02 ~max_hp:1. ()))
    (heals_is true);
  assert_that
    (heals (view ~last_hit:0.16 ~heal:0. ~hp:0.17 ~max_hp:1. ()))
    (heals_is true)

(* The guards gate HP rules only. *)
let test_applies_to_hp_rules _ =
  let rule trigger : Heal_rule.t =
    { item = Row 0; trigger; max_uses = 1; stock = None; hp_below = None }
  in
  assert_that
    (List.map
       (fun t -> Heal_guard.applies_to (rule t))
       [ Poisoned; Hp_yellow; Hp_below ])
    (equal_to [ false; true; true ])

let float_opt = equal_to ~printer:[%show: float option]

let play turns =
  List.fold_left
    (fun h (action, hp) ->
      Hit_history.menu (Hit_history.acted h action) ~hp:(Some hp))
    (Hit_history.menu Hit_history.start ~hp:(Some 100.))
    turns

let view_of h = Hit_history.view h ~rule:0 ~hp:50. ~max_hp:100.

(* An attack turn: the HP lost is the foe's hit. *)
let test_attack_measures_hit _ =
  let v = view_of (play [ (Attack, 70.) ]) in
  assert_that v.last_hit (float_opt (Some 30.));
  assert_that v.recent (equal_to [ Heal_guard.Attacked ])

(* A heal turn: the heal is its HP change plus the last hit; unknown before
   any hit. *)
let test_heal_measured _ =
  let after_heal = play [ (Heal 0, 120.) ] in
  assert_that (view_of after_heal).heal (float_opt None);
  let v = view_of (play [ (Heal 0, 110.); (Attack, 80.) ]) in
  assert_that v.heal (float_opt (Some 40.));
  assert_that v.recent (equal_to [ Heal_guard.Attacked; Healed ])

(* Another rule's heal is not this rule's. *)
let test_heal_per_rule _ =
  let h = play [ (Attack, 80.); (Heal 1, 120.) ] in
  assert_that (Hit_history.view h ~rule:0 ~hp:0. ~max_hp:1.).heal
    (float_opt None)

(* A menu with nothing done since the last (a move refused) measures
   nothing. *)
let test_same_turn _ =
  let h = play [ (Attack, 70.) ] in
  let h = Hit_history.menu h ~hp:(Some 70.) in
  assert_that (view_of h).last_hit (float_opt (Some 30.));
  assert_that (view_of h).recent (equal_to [ Heal_guard.Attacked ])

(* A new battler out (sent in, switched): nothing known of it yet, the hits
   and heals were the last battler's. *)
let test_lead_changed _ =
  let h = play [ (Attack, 70.); (Heal 0, 85.) ] in
  assert_that (view_of h).heal (float_opt (Some 45.));
  let v = view_of (Hit_history.lead_changed h) in
  assert_that v.last_hit (float_opt None);
  assert_that v.heal (float_opt None);
  assert_that v.recent (equal_to [])

(* After a send-in the first menu is the new battler's first read: the turn
   before is not measured against the fainted one's HP. *)
let test_send_in_not_measured _ =
  let h = Hit_history.acted (play [ (Attack, 30.) ]) Attack in
  let h = Hit_history.menu (Hit_history.lead_changed h) ~hp:(Some 100.) in
  assert_that (view_of h).last_hit (float_opt None);
  let h = Hit_history.menu (Hit_history.acted h Attack) ~hp:(Some 80.) in
  assert_that (view_of h).last_hit (float_opt (Some 20.))

(* Larry's battle: a heal turn read at 0.02 (the bar mid-slide, or a hit far
   over the last) measures the potion's gain at 0 or less. That is no
   measurement: the rule keeps its last gain, or has none. *)
let test_no_gain_not_kept _ =
  let h = play [ (Attack, 70.); (Heal 0, 85.); (Heal 0, 2.) ] in
  assert_that (view_of h).heal (float_opt (Some 45.));
  let h = play [ (Attack, 70.); (Heal 0, 5.) ] in
  assert_that (view_of h).heal (float_opt None)

(* A heal's gain is its turn's change plus the hit before it, fixed then: a
   smaller hit after it does not shrink it (Nemona's battle read 0.35, then
   0.00 against a hit of 0.16). *)
let test_gain_fixed_when_measured _ =
  let h = play [ (Attack, 70.); (Heal 0, 60.); (Attack, 50.) ] in
  assert_that (view_of h).heal (float_opt (Some 20.));
  assert_that (view_of h).last_hit (float_opt (Some 10.))

(* An unread HP between two turns: the turn after it is not measured from the
   read two turns back. *)
let test_unread_breaks_measure _ =
  let h = Hit_history.menu (Hit_history.acted (play []) Attack) ~hp:None in
  let h = Hit_history.menu (Hit_history.acted h Attack) ~hp:(Some 40.) in
  assert_that (view_of h).last_hit (float_opt None);
  assert_that (view_of h).recent
    (equal_to [ Heal_guard.Attacked; Heal_guard.Attacked ])

(* No HP read: the turn still counts, nothing is measured. *)
let test_no_hp_read _ =
  let h = Hit_history.acted Hit_history.start (Heal 0) in
  let v = view_of (Hit_history.menu h ~hp:None) in
  assert_that v.recent (equal_to [ Heal_guard.Healed ]);
  assert_that v.last_hit (float_opt None)

(* An impossible 0.00 HP read at an action menu (a standing lead has HP > 0)
   is ignored like an unread HP: it does not poison last_hit or heal on that
   turn or on the next turn when HP reads normally again. *)
let test_zero_hp_does_not_poison _ =
  let h = play [ (Attack, 70.); (Heal 0, 85.) ] in
  let h = Hit_history.menu (Hit_history.acted h Attack) ~hp:(Some 0.) in
  let v_zero = view_of h in
  assert_that v_zero.last_hit (float_opt (Some 30.));
  assert_that v_zero.heal (float_opt (Some 45.));
  assert_that v_zero.recent (equal_to [ Heal_guard.Attacked; Healed; Attacked ]);
  let h = Hit_history.menu (Hit_history.acted h Attack) ~hp:(Some 46.) in
  let v_next = view_of h in
  assert_that v_next.last_hit (float_opt (Some 30.));
  assert_that v_next.heal (float_opt (Some 45.));
  let h = Hit_history.menu (Hit_history.acted h Attack) ~hp:(Some 26.) in
  assert_that (view_of h).last_hit (float_opt (Some 20.))

let () =
  run_test_tt_main
    ("heal guard"
    >::: [
           "never a third heal in a row" >:: test_never_third_heal;
           "an attack ends the streak" >:: test_streak_broken;
           "a hit over the heal: attack" >:: test_hit_over_heal;
           "a heal over the hit: heal" >:: test_heal_outpaces;
           "the heal capped by the HP missing" >:: test_capped_gain;
           "a heal equal to the hit: attack" >:: test_heal_equal_hit;
           "unknown hit or heal: heal" >:: test_unknown_heals;
           "HP rules only" >:: test_applies_to_hp_rules;
           "an attack turn measures the hit" >:: test_attack_measures_hit;
           "a heal turn measures the heal" >:: test_heal_measured;
           "heals are measured per rule" >:: test_heal_per_rule;
           "a refused move is the same turn" >:: test_same_turn;
           "a new battler starts over" >:: test_lead_changed;
           "no HP read: the turn counts" >:: test_no_hp_read;
           "a heal of 0 or less: heal" >:: test_no_gain_heals;
           "a send-in's turn is not measured" >:: test_send_in_not_measured;
           "a gain of 0 or less is not kept" >:: test_no_gain_not_kept;
           "a gain is fixed when measured" >:: test_gain_fixed_when_measured;
           "an unread HP breaks the measure" >:: test_unread_breaks_measure;
           "an impossible 0 HP read does not poison history"
           >:: test_zero_hp_does_not_poison;
         ])
