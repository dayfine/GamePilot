module Failure = Engine_run.Failure
module Game = Sv_engine.Game
module Plan = Sv_engine.Plan

let ( let* ) = Result.bind

type config = { game : Sv_actions.Game_choice.t; slot : int }

let claim_action = "claim_dex_rewards"
let candies_action = "use_exp_candies"
let actions = [ claim_action; candies_action ]

let config_of_options options =
  let* game = Sv_actions.Game_choice.of_options options in
  let* slot = Sv_actions.Party_slot_choice.of_options options in
  Ok { game; slot }

let check_event (event : Plan.event) =
  match (event.kind, event.way) with
  | Named_action [], Some way when List.mem way actions -> Ok ()
  | Named_action _, Some way when List.mem way actions ->
      Error (event.id ^ ": " ^ way ^ " takes no args")
  | _ ->
      Error
        (event.id ^ ": dex-rewards' plans name only "
        ^ String.concat " and " actions)

let check_plan (plan : Plan.t) =
  match plan.checkpoint.events with
  | [] -> Error (plan.checkpoint.checkpoint_id ^ ": no event")
  | events ->
      List.fold_left
        (fun acc event -> Result.bind acc (fun () -> check_event event))
        (Ok ()) events

let no_args (event : Plan.event) run = function
  | [] -> run ()
  | (key, _) :: _ ->
      Error
        (Failure.cause ~repeats:true "bad_args"
           (event.id ^ ": " ^ key ^ " is not an arg"))

let claim ~log ~picture cfg event =
  let game = Sv_actions.Game_choice.name cfg.game in
  no_args event (fun () ->
      log ("Claiming the Pokédex's rewards in Pokémon " ^ game ^ ".");
      Result.map ignore (Live_dex_rewards.claim ~picture ~log ()))

let candies ~log ~picture cfg event =
  no_args event (fun () ->
      Result.map ignore
        (Live_dex_rewards.use_candies ~picture ~log ~slot:cfg.slot ()))

let no_handler what () =
  Error
    (Failure.cause ~repeats:true "no_handler"
       ("dex-rewards runs "
       ^ String.concat " and " actions
       ^ " only, no " ^ what))

let make ~log ~picture cfg : Game.t =
  {
    run_own = (fun _ _ -> no_handler "walk" ());
    run_builtin = (fun _ -> no_handler "talk, answer, scene or save" ());
    game_actions =
      [
        (claim_action, claim ~log ~picture cfg);
        (candies_action, candies ~log ~picture cfg);
      ];
    flag_holds = (fun _ -> false);
    position = (fun () -> None);
    pose_matches = None;
    move_to_start = None;
    between_rounds = (fun () -> Ok ());
    save = Sv_actions.Live_tutorial_save.run ~picture ~log;
    reload = no_handler "reload";
    log;
  }
