(** Reader: BDSP's screen for a Pokémon just received, the caught Pokémon on a
    dark blue background where the game asks for a nickname ("give a nickname to
    ...?", Yes / No) and, with a full party, says where it was sent. After a
    wild battle it shows only for a catch: the foe fainting, our party blacking
    out or the foe fleeing go from the battle (and its EXP panel) straight to
    the black screen.

    Ported from PokemonBDSP/Inference/PokemonBDSP_ReceivePokemonDetector.cpp
    (https://github.com/PokemonAutomation/Arduino-Source): two tall boxes down
    the left and right of the screen, each a solid colour (channel stddevs
    adding up to 20 at most, channels to 100 at least) of the background's blue.
    No text is read, so the game language does not matter.

    Where we deliberately differ: the fork accepts the blue's channel shares
    within 0.15 of its own; we take 0.10. At 0.15 any flat grey passes (0.142
    away), and a false read here is a false catch. Ours still takes the blue
    with 12 more or less in one channel down to a channel sum of 150 (0.082
    away), 10% toward mid-grey (0.031) or any change of brightness (none).

    TODO(test): no capture of this screen exists yet (no BDSP catch run went
    past the EXP panel). The colour is the fork's; the reader's tests on console
    frames are all screens it must not take for it. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two background probes, relative to [picture]. *)

val shown : Effects.measurements -> bool
(** [true] when both boxes hold the background's solid blue; [false] when either
    differs or is absent from the frame. *)
