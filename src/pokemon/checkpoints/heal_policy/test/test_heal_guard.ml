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

(* A new battler out: nothing known of it yet. *)
let test_lead_changed _ =
  let v = view_of (Hit_history.lead_changed (play [ (Attack, 70.) ])) in
  assert_that v.last_hit (float_opt None);
  assert_that v.recent (equal_to [])

(* No HP read: the turn still counts, nothing is measured. *)
let test_no_hp_read _ =
  let h = Hit_history.acted Hit_history.start (Heal 0) in
  let v = view_of (Hit_history.menu h ~hp:None) in
  assert_that v.recent (equal_to [ Heal_guard.Healed ]);
  assert_that v.last_hit (float_opt None)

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
         ])
