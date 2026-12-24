(* Setup_battle's item steps on a fake battle: how long a Guard Spec is taken to
   last when items are missing. Each menu is played as the script runner plays
   it: the due item, and after a failed one the question once more. *)

open Battle_policy
open Frlg_actions

type menu = { status : Turn_policy.status; foe_index : int }

let awake = { status = Healthy; foe_index = 0 }
let asleep = { awake with status = Asleep }
let next_foe = { awake with foe_index = 1 }

let policy =
  Setup_battle_args.decode_policy ~foes:[ "pidgeot"; "pidgeot" ]
    [ ("setup_spa", `Int 6); ("setup_guard_accuracy", `Bool true) ]

let view menu : Turn_policy.view =
  {
    hp = 160.0;
    max_hp = 160.0;
    status = menu.status;
    lead_speed = 95;
    foe_index = menu.foe_index;
    foe_name = "pidgeot";
    foe_fill = 1.0;
    foe_charging = false;
    sun_turns = 0;
    surf_empty = false;
  }

(* The items tried, menu by menu; "-" follows one that was missing. *)
let play ~missing menus =
  let rt = Setup_battle.new_runtime () in
  let play_menu menu =
    let tried = ref [] in
    let game_steps : Setup_battle.game_steps =
      {
        read_view =
          (fun ~surf_empty:_ ~last_hp_ratio:_ ~last_foe_index:_ ->
            (1.0, menu.foe_index, view menu));
        use_bag_item =
          (fun ~needs_party:_ item ->
            let found = not (List.mem item missing) in
            tried := (if found then item else item ^ "-") :: !tried;
            found);
      }
    in
    let due () = Setup_battle.item_due ~log:ignore policy game_steps rt in
    if
      due () && not (Setup_battle.use_due_item ~log:ignore policy game_steps rt)
    then ignore (due ());
    if !tried = [] then "attack" else String.concat " " (List.rev !tried)
  in
  String.concat "; " (List.map play_menu menus)

let cures = [ "awakening"; "full-heal" ]

let case name ~missing menus expectation : Table_test.case =
  { name; input = (fun () -> play ~missing menus); expectation }

let cases =
  [
    case "a Guard Spec is renewed at the fifth menu after it" ~missing:[]
      [ awake; awake; awake; awake; awake; awake ]
      "guard-spec; x-special; x-special; x-special; x-special; guard-spec";
    case "two missing cures at one menu take one turn off it" ~missing:cures
      [ awake; asleep; awake; awake; awake; awake ]
      "guard-spec; awakening- full-heal-; x-special; x-special; x-special; \
       guard-spec";
    case "menus count again after a failed item and for the next foe"
      ~missing:cures
      [ awake; asleep; asleep; next_foe; next_foe; next_foe ]
      "guard-spec; awakening- full-heal-; attack; x-special; x-special; \
       guard-spec";
  ]

let () = Table_test.run "setup battle: Guard Spec turns" cases
