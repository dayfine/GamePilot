(** Moving the in-battle Bag's cursor onto a medicine by reading the list
    ({!Bdsp_readers.Medicine_list}), never by counting from the top.

    GamePilot's own module (not in the fork). The Bag remembers its cursor
    within a battle: on console A (2026-11-29, battle-catch-testing-10) the
    second heal opened with the cursor on Full Restore, so the five Downs that
    reached it from the top the first time went on to Paralyze Heal, and the
    third heal's to a PP item. Here the list is read after each press: when the
    medicine's icon shows on one of the seven rows the cursor moves the rows
    between them; when it shows on none, the cursor steps toward where the
    medicine should be ({!toward}) and, after {!max_presses} without seeing it,
    the other way. Console A's list wraps (2026-11-30, testing-1); a list that
    wraps at its ends and one that stops there are both searched that way.
    Nothing is confirmed until {!check} reads the cursor on the medicine. *)

(** A cursor press on the list. *)
type direction =
  | Up  (** Toward the top of the list. *)
  | Down  (** Toward its end. *)

type game_steps = {
  read_list : unit -> Bdsp_readers.Medicine_list.view option;
      (** The list after the last press settled, for the medicine sought; [None]
          when it does not show. *)
  press : direction -> unit;  (** One cursor press. *)
  log : string -> unit;  (** A line for the run's log. *)
}
(** What finding a medicine reads and presses. *)

val max_presses : int
(** 30: presses one way without seeing the medicine before turning back, more
    than the 20 rows a medicine's row may be given plus the seven shown. *)

val toward : cursor_row:int -> item_row:int -> direction
(** Where to look first: [Up] when the medicine's row in the pocket is above the
    cursor's (or the same, which means the cursor's row is not known), else
    [Down]. *)

val select :
  game_steps -> name:string -> first:direction -> (unit, string) result
(** Moves the cursor until the list shows it on the named medicine, looking
    [first] that way; an error (the catch pauses) when the list does not show or
    the medicine is not found either way. *)

val check : game_steps -> name:string -> (unit, string) result
(** The list shows the cursor on the named medicine now; else an error naming
    where the cursor and the medicine are, so nothing is used. *)

val live_game_steps :
  press:(direction -> unit) -> log:(string -> unit) -> string -> game_steps
(** Live steps for the named medicine: [read_list] waits for the list (5 s at
    most) and takes it once two reads 250 ms apart agree, so a list sliding in
    or scrolling is not taken for where the cursor rests. Subscribe
    {!Bdsp_readers.Medicine_list.probes} for the medicine around their use. *)
