(** Reader: the BDSP overworld X menu.

    Ported from the fork's
    [SerialPrograms/Source/PokemonBDSP/Inference/PokemonBDSP_MenuDetector.cpp]:
    five white vertical stripes between the menu icons plus a central cross box
    whose channel stddev sum is at least 100. Differs from the fork by requiring
    at least three of the five stripes to be white so a selected menu tile whose
    highlight border overlaps adjacent stripes is still detected. *)

val probes :
  picture:Wire.box -> ?skip_new_banner:bool -> unit -> Wire.probe_spec list
(** The six probes {!shown} needs, relative to [picture]. *)

val shown : Effects.measurements -> bool
(** [true] when at least three of the five stripes are white and the central
    cross has stddev sum >= 100. [false] when fewer stripes are white or the
    cross probe is missing. *)
