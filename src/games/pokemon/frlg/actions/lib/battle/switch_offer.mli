(** A trainer's "Will <player> change POKéMON?" between their Pokémon, under the
    Shift battle style (pokefirered battle_message.c). Its YES/NO stands where a
    move learn's does ({!Frlg_readers.Battle_yes_no.move_learn}); the message's
    second line tells them apart: ["POKéMON?"] here, ["room for <move>?"] or
    ["<move>?"] in a move learn. Read white on teal
    ({!Frlg_text.Line_reading.light_ink}), English only: another language's
    prompt stays a move learn. Not in the fork, whose farmers play the Set style
    or mash B. *)

val text : string
(** ["POKéMON?"]: the prompt's second line. *)

val line : Frlg_text.Text_lines.t
(** The battle message's second line ({!Frlg_text.Text_lines.battle_message} 1).
*)

val shows : Effects.measurements -> bool
(** The line reads as {!text}, with {!probes} subscribed. *)

val probes : unit -> (Wire.probe_spec list, string) result
(** The line's template for {!text}, or [Error] if it cannot be drawn. *)

val read : unit -> bool
(** {!shows} on the first frame within a second that carries the line's probe,
    {!probes} subscribed for the look; [false] if none comes. *)
