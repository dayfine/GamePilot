(* The League's top-up between fights, from the party menu's status to the items
   used on the lead. *)

open Battle_policy

let top_up status bag =
  Between_fights.plan ~reserve:[]
    {
      hp = 160;
      max_hp = 160;
      status = Frlg_actions.League_actions.status_of_party status;
      bag;
    }

let check name ok = if not ok then failwith name

let () =
  let statused = Some Frlg_readers.Party_health.Statused in
  let bag = [ ("antidote", 1); ("full-heal", 2) ] in
  check "a burned lead takes a Full Heal" (top_up statused bag = [ "full-heal" ]);
  check "an Antidote is not spent on an unknown status"
    (top_up statused [ ("antidote", 1) ] = []);
  check "a healthy lead takes nothing"
    (top_up (Some Healthy) bag = [] && top_up None bag = [])
