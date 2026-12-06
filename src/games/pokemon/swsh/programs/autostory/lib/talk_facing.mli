(** Sword and Shield: talk to someone next to the player whose side is not known
    for sure, such as a grunt in Team Yell's line at the Budew Drop Inn's desk,
    which shuffles between runs. For each heading in turn, a short stick tap
    turns the player that way, then A talks; a heading whose A opens no dialog
    moves on to the next. New code, no fork counterpart. *)

type game_steps = {
  face : float -> (unit, Engine_run.Failure.cause) result;
      (** A short stick tap toward the heading, in degrees; [Error] when the
          stick cannot point that way. *)
  talk : unit -> (unit, Engine_run.Failure.cause) result;
      (** A, then on to whatever the talk leads to; [talk_no_text] when A opens
          no dialog. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What talking from several facings reads and does in the game. *)

val run :
  game_steps -> faces:float list -> (unit, Engine_run.Failure.cause) result
(** [talk] straight away when [faces] is empty; otherwise, for each heading,
    [face] then [talk], until one opens a dialog. [Error] (cause
    {!Mash_control.no_text_code}) when none does; any other failure, a [face]
    one included, is returned at once. *)

val faces_of_args : Json_field.obj -> (float list, string) result
(** An event's optional [face]: a list of headings in degrees (0 is up the
    screen), empty when absent. *)
