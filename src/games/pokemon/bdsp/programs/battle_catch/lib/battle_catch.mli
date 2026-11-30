(** Standalone BDSP wild-battle catcher program ([bdsp.battle_catch]).

    GamePilot's own program wiring {!Battle_catch_options},
    {!Bdsp_actions.Battle_catch_steps}, and {!Pokemon_catch.Catch_runner} so a
    live battle (such as a parked shiny legendary from [bdsp.static_rng]) can be
    caught automatically without ever selecting Run. *)

val run_outcome :
  picture:Wire.box ->
  medicine_icons:(string * string) list ->
  ball_icons:(string * string) list ->
  ?options:Run_options.t ->
  unit ->
  (Pokemon_catch.Catch_runner.outcome * string, string) result
(** {!run}'s catch, with the runner's outcome beside its summary line, so a
    caller can tell a fainted foe ({!Pokemon_catch.Catch_runner.Foe_fainted})
    from a pause; [Error] for invalid [options]. Only
    {!Pokemon_catch.Catch_runner.Caught} is a catch. *)

val run :
  picture:Wire.box ->
  medicine_icons:(string * string) list ->
  ball_icons:(string * string) list ->
  ?options:Run_options.t ->
  unit ->
  bool * string
(** Runs [bdsp.battle_catch] on the active BDSP battle screen using [picture]
    and checked [options]. [medicine_icons] are the medicines' icon templates,
    each name with its PNG's bytes ({!Bdsp_readers.Medicine_list.icon_assets},
    read by the caller); a heal with a medicine missing there pauses the catch.
    [ball_icons] are the balls' ({!Bdsp_readers.Ball_carousel.icon_assets}): a
    throw of a ball missing there pauses the catch with nothing thrown. Returns
    [(caught, summary_line)]. *)
