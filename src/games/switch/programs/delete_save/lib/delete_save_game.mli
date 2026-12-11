(** Game-agnostic checkpoint module for [switch.delete-save]: loads and checks
    its [01-delete-save.plan.json] and runs {!Switch.Delete_save.delete} for the
    game selected by [--options game=GAME]. Not finding the game in the first
    rows of Delete Save Data counts as a pass on Switch HOME. *)

type plan = {
  checkpoint_id : string;
      (** Checkpoint identifier, e.g. ["01-delete-save"]. *)
  title : string;  (** Short description shown in guides and logs. *)
}
(** Validated [switch.delete-save] checkpoint plan. *)

type game_steps = {
  delete : unit -> (Switch.Delete_save.outcome, string) result;
      (** Runs the unattended delete-save flow for the target game. *)
  log : string -> unit;  (** Writes a line to the run log. *)
}
(** What the game reads and does on the console. *)

val live_game_steps :
  log:(string -> unit) ->
  picture:Wire.box ->
  tile:Switch.Home_screen.tile_color ->
  Switch.Delete_save.game ->
  game_steps
(** Live steps backed by {!Switch.Delete_save.delete}. *)

val load_plan : string -> (plan, string) result
(** Reads and validates a [switch.delete-save] plan file: requires format
    ["gamepilot-checkpoint/1"], game ["switch"], and one or more [delete_save]
    game actions with no arguments. *)

val run : game_steps -> (unit, string * string) result
(** Runs one delete-save attempt; returns [Ok ()] on [Deleted] or [Not_in_list],
    or [Error ("delete_save_failed", detail)] on failure. *)
