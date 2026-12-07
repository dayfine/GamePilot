(** Reader: a choice box's rows and which one is highlighted (the screen's
    choice rows reading). Ported from PokemonLZA_DialogChoiceBox.cpp: the panel
    ends at the bottom right and grows left to fit its longest row; rows are
    read from the bottom up, at most six. It reads when exactly one row is
    highlighted and there are two rows at least.

    Where it differs: the highlight is followed left to x 960 at most (the fork
    goes on to the frame's edge), so the probes stay short. *)

type t = { count : int; selected : int }
(** The rows, and the highlighted one, 0 the top. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes {!read} needs, for a game picture at [picture] in the frame. *)

val read : Effects.measurements -> t option
(** The rows, or [None] when they do not read (or a probe is missing). *)
