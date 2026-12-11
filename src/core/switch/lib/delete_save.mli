(** Deleting one game's save data from System Settings (on a firmware whose Data
    Management lists Delete Save Data last): fixed presses, holds and waits,
    either attended in two steps ({!to_caution}, then {!confirm} after a person
    looks) or unattended ({!delete}, for sequences). The screens are read by
    {!Delete_save_screen} on the whole frame ([native] viewport); an unexpected
    screen stops with an error. *)

type game = { key : string; icon_png : string }
(** The game whose save is deleted: a short key and its icon on its "Delete Save
    Data for <user>" page as PNG bytes, in frame pixels. *)

val to_caution :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  game ->
  (unit, string) result
(** Closes the running game and goes to [game]'s Caution screen in System
    Settings > Data Management > Delete Save Data, its red button selected.
    Deletes nothing. [Error] (nothing deleted) when the picture is not the whole
    frame, no row is the game, or a screen is not the one expected. *)

val confirm : log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** On the Caution screen with the red button selected ({!to_caution}'s end): A
    on it, OK on "Successfully deleted save data.", HOME. [Error] without a
    press when the red button is not showing selected, and after the one A when
    the success popup does not show. *)

(** Result of an unattended {!delete} run. *)
type outcome =
  | Deleted  (** Save data was found, deleted, and HOME reached. *)
  | Not_in_list
      (** The game had no save in the first rows of the list; HOME reached. *)

val delete :
  log:(string -> unit) ->
  picture:Wire.box ->
  Home_screen.tile_color ->
  game ->
  (outcome, string) result
(** Unattended delete for sequences: closes any running game, deletes [game]'s
    save data from System Settings, and returns to HOME. Returns
    [Ok Not_in_list] on HOME when [game] has no save in the first rows; [Error]
    on an unexpected screen. *)
