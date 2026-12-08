(** Reader: BDSP's screen for a Pokémon just received (solid dark-blue
    background with nickname prompt), shown after a wild battle only on a catch.

    Ported from [PokemonBDSP/Inference/PokemonBDSP_ReceivePokemonDetector.cpp].
    Language-independent (no text read). Where we differ: we use a tighter blue
    channel-share tolerance than the fork so flat grey never falsely triggers a
    catch. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two background probes, relative to [picture]. *)

val shown : Effects.measurements -> bool
(** [true] when both boxes hold the background's solid blue; [false] when either
    differs or is absent from the frame. *)
