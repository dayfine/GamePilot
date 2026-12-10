(** Checks the party is the one the plan expects (GamePilot's own: the fork's
    AutoStory never reads the party): each named slot's moves, as the type icons
    on its summary's moves page show them, top first
    ({!Sv_readers.Summary_moves}, {!Sv_readers.Type_icon.shows}). Reads the
    pages as {!Party_lead} does and changes nothing. Levels and species are not
    checked yet: no reader reads them. *)

type game_steps = {
  read_moves : member:int -> (Wire.rgb option list, string) result;
      (** As {!Party_lead.game_steps}' [read_moves]: from the overworld to party
          slot [member]'s moves page and back, its four slots' type icon colours
          ([None]: empty). *)
  log : string -> unit;
}
(** What checking the party reads in the game. *)

val run :
  game_steps -> slots:Sv_rules.Action.party_slot list -> (unit, string) result
(** Reads every slot of [slots]: each must show its moves' types in order with
    the slots below them empty. Fails once all are read, naming each slot that
    differs with what it expected and what it read. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** {!Party_lead.probes}. *)

val live_game_steps : log:(string -> unit) -> game_steps
(** The Switch's steps, under {!probes}: {!Party_lead.live_game_steps}' moves
    page reads. *)
