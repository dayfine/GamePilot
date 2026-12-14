module BCS = Bdsp_actions.Battle_catch_steps
module CR = Pokemon_catch.Catch_runner
module Opts = Battle_catch_options

let caught_line target (s : CR.summary) =
  Printf.sprintf
    "bdsp.battle_catch: CAUGHT %s (turns=%d balls=%d switches=%d heals=%d)"
    target s.turns s.balls_thrown s.switches s.heals

let paused_line target reason (s : CR.summary) =
  Printf.sprintf "bdsp.battle_catch: paused on %s (%s; turns=%d balls=%d)"
    target reason s.turns s.balls_thrown

let fainted_line target (s : CR.summary) =
  Printf.sprintf
    "bdsp.battle_catch: FOE FAINTED, %s not caught (turns=%d balls=%d)" target
    s.turns s.balls_thrown

let format_outcome target = function
  | CR.Caught s -> (true, caught_line target s)
  | CR.Paused { reason; summary } -> (false, paused_line target reason summary)
  | CR.No_balls s ->
      ( false,
        Printf.sprintf "bdsp.battle_catch: out of balls on %s (thrown=%d)"
          target s.balls_thrown )
  | CR.Foe_ended s ->
      ( false,
        Printf.sprintf "bdsp.battle_catch: foe ended on %s (turns=%d)" target
          s.turns )
  | CR.Foe_fainted s -> (false, fainted_line target s)
  | CR.Got_away { summary; _ } ->
      ( false,
        Printf.sprintf "bdsp.battle_catch: ran from %s (turns=%d)" target
          summary.turns )
  | CR.Failed { reason; summary } ->
      ( false,
        Printf.sprintf "bdsp.battle_catch: failed on %s (%s; turns=%d)" target
          reason summary.turns )

let initial_move_slot () =
  match Sys.getenv_opt "GAMEPILOT_BDSP_LEAD_MOVE" with
  | Some s -> Option.value ~default:1 (int_of_string_opt (String.trim s))
  | None -> 1

let run_checked ~picture (cfg : Opts.t) =
  Effects.show_log ("Starting bdsp.battle_catch: " ^ Opts.format_summary cfg);
  let steps =
    BCS.make ~log:Effects.show_log ~initial_move_slot:(initial_move_slot ())
      ~fallback_ball_steps:cfg.fallback_ball_steps
      {
        picture;
        party_rows = cfg.start.party_rows;
        bag = cfg.bag;
        timing = BCS.default_timing;
      }
  in
  let outcome =
    CR.run ~log:Effects.show_log ~fainted:cfg.start.fainted steps cfg.policy
  in
  Ok (outcome, snd (format_outcome cfg.target outcome))

let run_outcome ~picture ~medicine_icons ~ball_icons
    ?(options = Run_options.none) () =
  match Opts.of_run_options options with
  | Error e -> Error ("bdsp.battle_catch: invalid options: " ^ e)
  | Ok cfg ->
      run_checked ~picture
        { cfg with bag = { cfg.bag with medicine_icons; ball_icons } }

let run ~picture ~medicine_icons ~ball_icons ?options () =
  match run_outcome ~picture ~medicine_icons ~ball_icons ?options () with
  | Error line -> (false, line)
  | Ok (CR.Caught _, line) -> (true, line)
  | Ok (_, line) -> (false, line)
