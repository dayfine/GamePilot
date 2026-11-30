(** How a BDSP wild battle ended, read from the screens after it: a catch, the
    foe fainting, or neither.

    Ported from the end of the catch in
    PokemonBDSP/Programs/PokemonBDSP_BasicCatcher.cpp
    (https://github.com/PokemonAutomation/Arduino-Source): from the EXP panel
    on, B is pressed until the battle's black screen is over, and the battle was
    a catch only if the screen for a Pokémon received showed on the way
    ({!Bdsp_readers.Receive_pokemon_screen}); until then the fork takes the
    battle for a faint. As there, the step waits 400 ms once the received screen
    is gone and 1 s once the black screen is over. In BDSP a catch goes EXP
    panel, then that screen with its nickname prompt, then black; a foe that
    fainted goes EXP panel, then black. B answers No to the nickname prompt, so
    the keyboard never opens, and B on any other prompt never says Yes.

    Where we deliberately differ: the screen must read for {!receive_hold_ms},
    with no B pressed until it has (the fork takes one frame); the black screen
    must hold {!timing.black_hold_ms} (the fork's holds 500 ms) and the picture
    must come back within [timing.timeout_ms], or the step pauses with no
    verdict (the fork waits for it with no limit of its own); and the step
    presses B once a frame rather than mashing it. The fork's answer to a party
    member's move-learning prompt (found by its arrow) is not ported: that
    prompt is not handled, and the step times out with no catch reported. Nor is
    an evolution, which in BDSP comes after the black screen and before the
    received screen: a catch then reads as the foe fainting, a failure, never a
    false catch. *)

type timing = {
  press_hold_ms : int;  (** How long B is held. *)
  press_cooldown_ms : int;  (** The wait after each B. *)
  black_hold_ms : float;
      (** How long the black screen, and then the picture after it, must hold.
      *)
  timeout_ms : int;
      (** The most the step waits for the battle to end (the fork mashes B for
          120 s). *)
}
(** Press and wait timings for {!finish}. *)

val receive_hold_ms : float
(** How long {!Bdsp_readers.Receive_pokemon_screen} must read before the battle
    counts as a catch: 300 ms. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes {!finish} reads beyond the battle's: the received screen's
    ({!Bdsp_readers.Receive_pokemon_screen.probes}). The caller subscribes them
    by the first ball (no catch comes before it), and the battle's own,
    {!Bdsp_readers.Battle_exp_panel} and {!Switch.Black_screen} among them,
    before {!finish}. *)

val finish :
  log:(string -> unit) ->
  timing ->
  balls_thrown:int ->
  Effects.measurements ->
  (Pokemon_catch.Catch_runner.event, string) result
(** [finish ~log timing ~balls_thrown first]: from [first], the frame that
    showed the battle's end, press B through the screens after a battle until
    its black screen is over, and say how it ended:
    {!Pokemon_catch.Catch_runner.Caught} when the received screen showed and a
    ball was thrown, {!Pokemon_catch.Catch_runner.Foe_fainted} when the EXP
    panel showed and the received screen did not, and
    {!Pokemon_catch.Catch_runner.Unexpected} for anything else (the received
    screen with no ball thrown, a battle ended with neither screen, as when the
    foe fled or our party blacked out, a black screen the picture never came
    back from, or no end within [timing.timeout_ms]). Never [Caught] on a black
    screen or an EXP panel alone. *)
