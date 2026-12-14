(** Whether a wild foe that ended the battle fled ("Wild RAIKOU fled!") rather
    than roared us away ("Wild RAIKOU used ROAR!"), read off the battle's first
    message line while the battle's events are watched
    ({!Frlg_battle.Battle_steps}' [on_frame]). A roamer flees on its turn until
    Mean Look holds it (pokefirered's battle_util.c); a flight keeps the
    session, a Roar does not (the console needs a reset after it). GamePilot's
    own: the fork catches a roamer with a Master Ball on turn 1. English text
    only. *)

type t
(** One battle's watch. *)

val fled_line : string -> string
(** ["Wild " ^ shown_name ^ " fled!"]. *)

val used_line : string -> string
(** ["Wild " ^ shown_name ^ " used"]: the line every move of the foe opens with,
    ROAR's too; a candidate so a move's line never reads as a flight. *)

val reads_needed : int
(** Frames the flight's line must read on (2): one look could be a misread. *)

val make : shown_name:string -> (t, string) result
(** A watch for the foe the battle names [shown_name] (["RAIKOU"]), its line
    probes' templates uploaded; [Error] when a line cannot be drawn. *)

val of_probes : shown_name:string -> Wire.probe_spec list -> t
(** As {!make} with the probes given (tests). *)

val probes : t -> Wire.probe_spec list
(** The probes to subscribe while the battle is watched. *)

val see : t -> Effects.measurements -> unit
(** One frame: counts it when the line reads the flight. *)

val fled : t -> bool
(** The flight's line read on {!reads_needed} frames or more. *)

val fled_asleep : t -> float option
(** The foe's HP ratio when it {!fled} with the HUD showing it asleep on a
    flight frame: a roamer picks its run before the turn's moves, so a faster
    Hypnosis can land and the roamer still flee, asleep (pokefirered's
    battle_main.c runs a chosen escape whatever the status). [None] otherwise.
*)
