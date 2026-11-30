(** Which member a Fly uses, and the Fly: the plan's slot, else the member the
    run remembers ({!Field_move_memory}), else the first that knows Fly, read
    ({!Fly_user.read}) and remembered. A Fly with a remembered member that fails
    as if the member could not fly (the party still open after FLY, no fly map,
    no landing) forgets it, closes the menus and reads the party again once
    before failing. GamePilot's own: the fork's AutoStory reads no Fly user. *)

type game_steps = {
  read_user : unit -> (Fly_user.user, Pokemon_engine.Failure.cause) result;
      (** The first member that knows Fly, read off the summaries. *)
  fly_with : Fly_user.user -> (unit, Pokemon_engine.Failure.cause) result;
      (** The Fly itself, with this member ({!Fly.fly}). *)
  close_menus : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** Back to the overworld from wherever a failed Fly left the menus. *)
}
(** What the choice reads and does in the game. *)

val retried_codes : string list
(** The failures a remembered member's Fly is read again for: [fly_unavailable],
    [fly_no_takeoff], [fly_no_landing], [no_member_menu]. *)

val fly :
  log:(string -> unit) ->
  Field_move_memory.t ->
  game_steps ->
  planned:Fly_user.user option ->
  (unit, Pokemon_engine.Failure.cause) result
(** Flies with [planned] when the plan names a slot (nothing read or
    remembered), else as above, logging ["Fly: slot N (remembered)."] when the
    remembered member flies. *)
