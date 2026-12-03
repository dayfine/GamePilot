open Checkpoint_state

let known_moves_count = 4

let read_forget_list () : Pokemon_battle.Level_up.forget_list =
  {
    offered = Summary_moves.read_offered ();
    known = List.init known_moves_count Summary_moves.read_row;
  }

let battle_game_steps ~log () =
  Frlg_battle.Battle_steps.make ~log ~read_forget_list
    ~is_switch_offer:Switch_offer.read ()

let battle_on t wrap script =
  Effects.with_probes Frlg_battle.Battle_look.probes (fun () ->
      Pokemon_battle.Scripted_battle.run ~log:t.config.log
        (wrap (battle_game_steps ~log:t.config.log ()))
        script)

let battle t script = battle_on t Fun.id script

let find_battle t ~pace ~patch () =
  Paced_battle.find ~log:t.config.log ~pace ~patch
    ~stands:(fun at -> t.at <- Some at)
    (Paced_battle.reckoned t.at)

let known_moves t ~slot = Summary_moves.read_known ~log:t.config.log ~slot
let species_at t slot = List.nth_opt (Party_roster.to_list !(t.party)) (slot - 1)
