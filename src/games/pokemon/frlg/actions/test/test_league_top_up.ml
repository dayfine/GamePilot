(* The League's top-up between fights, from the party menu's status to the items
   used on the lead. *)

open OUnit2
open Matchers
open Battle_policy

let statused = Some Frlg_readers.Party_health.Statused
let full_hp = 160

let top_up status bag =
  Between_fights.plan ~reserve:[]
    {
      hp = full_hp;
      max_hp = full_hp;
      status = Frlg_actions.League_actions.status_of_party status;
      bag;
    }

let uses items = equal_to ~printer:(String.concat ", ") items
let both_cures = [ ("antidote", 1); ("full-heal", 2) ]

let statused_takes_a_full_heal _ =
  assert_that (top_up statused both_cures) (uses [ "full-heal" ])

let antidote_is_not_spent _ =
  assert_that (top_up statused [ ("antidote", 1) ]) (uses [])

let healthy_takes_nothing _ =
  assert_that (top_up (Some Healthy) both_cures) (uses [])

let unread_status_takes_nothing _ =
  assert_that (top_up None both_cures) (uses [])

let () =
  run_test_tt_main
    ("league_top_up"
    >::: [
           "a statused lead takes a Full Heal, not an Antidote"
           >:: statused_takes_a_full_heal;
           "an Antidote is not spent on an unknown status"
           >:: antidote_is_not_spent;
           "a healthy lead takes nothing" >:: healthy_takes_nothing;
           "a lead whose status was not read takes nothing"
           >:: unread_status_takes_nothing;
         ])
