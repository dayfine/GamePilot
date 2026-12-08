(** How a BDSP wild battle ended, read from the screens after it: a catch, the
    foe fainting, or neither.

    Ported from [PokemonBDSP/Programs/PokemonBDSP_BasicCatcher.cpp]: presses B
    from the EXP panel through the black screen, reporting a catch only if
    {!Bdsp_readers.Receive_pokemon_screen} showed. Where we differ: requires
    hold durations on received and black screens, uses a bounded timeout, and
    does not handle move-learning or evolution prompts. *)

type timing = {
  press_hold_ms : int;  (** How long B is held. *)
  press_cooldown_ms : int;  (** The wait after each B. *)
  black_hold_ms : float;
      (** How long the black screen, and then the picture after it, must hold.
      *)
  timeout_ms : int;
      (** Maximum wait in ms for the battle to finish and return to the picture.
      *)
}
(** Press and wait timings for {!finish}. *)

val receive_hold_ms : float
(** How long {!Bdsp_readers.Receive_pokemon_screen} must read before the battle
    counts as a catch: 300 ms. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Extra probes {!finish} needs beyond the battle's own:
    {!Bdsp_readers.Receive_pokemon_screen.probes}, subscribed by the first ball
    alongside {!Bdsp_readers.Battle_exp_panel} and {!Switch.Black_screen}. *)

val finish :
  log:(string -> unit) ->
  timing ->
  balls_thrown:int ->
  Effects.measurements ->
  (Pokemon_catch.Catch_runner.event, string) result
(** Press B from the end-of-battle frame [first] until the black screen clears.
    Returns [Caught] only if the received screen showed after a ball throw,
    [Foe_fainted] on EXP panel without it, and [Unexpected] otherwise. *)
