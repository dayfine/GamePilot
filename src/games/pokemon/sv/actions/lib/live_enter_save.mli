(** Live effect-handler wiring for {!Enter_save}: subscribes
    {!Sv_readers.Overworld.probes} and drives {!Enter_save.run} through
    {!Effects}. *)

val run : log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** Enters a saved SV game from the post-launch screen until the overworld
    minimap appears. *)
