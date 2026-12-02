(** Sets Sword and Shield's story Options (Text Speed Fast, Battle Effects Off,
    Battle Style Set, Send to Boxes Automatic, Give Nicknames Don't give,
    Autosave Off, Skip Movies On) idempotently and returns to the overworld. *)

type screen = {
  main_menu : bool;  (** The red X menu is on screen. *)
  options_shown : bool;  (** The lavender Options screen is on screen. *)
  selected_row : int option;  (** Visible slot 0..6 of the highlighted row. *)
  selected_column : Swsh_readers.Options_menu.column option;
      (** Active value column on the highlighted row. *)
  save_screen : Swsh_readers.Save_screen.t;  (** Save screen state. *)
}
(** Options screen observations read from one frame. *)

type game_steps = {
  read_screen : unit -> screen;  (** Read the current options/menu state. *)
  submit : Wire.command list -> unit;
      (** Send inputs and wait for completion. *)
  now : unit -> float;  (** Current monotonic time in ms. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** Game observations and inputs for setting options. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Opens Options from the X menu, sets each target row to its story value
    (rightmost for Text Speed, Battle Effects, Battle Style, Send to Boxes, Give
    Nicknames, and Autosave; leftmost [On] for Skip Movies), confirms with B,
    and closes the X menu. *)
