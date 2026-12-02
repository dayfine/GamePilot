(** Mash A/B through Sword and Shield dialog and cutscenes until X confirms free
    overworld control. *)

type screen = {
  main_menu : bool;  (** The red X menu is on screen. *)
  battle_menu : bool;  (** The battle command menu is on screen. *)
  dialog : Swsh_readers.Dialog_box.t;  (** Bottom dialog box state. *)
  fade : Swsh_readers.Fade.t;  (** Full-screen fade state. *)
}
(** Screen observations used while clearing scenes and dialog. *)

type game_steps = {
  read_screen : unit -> screen;  (** Read the current screen state. *)
  submit : Wire.command list -> unit;
      (** Send inputs and wait for completion. *)
  close_menu : unit -> (unit, Engine_run.Failure.cause) result;
      (** Close the red X menu back to the overworld. *)
  now : unit -> float;  (** Current monotonic time in ms. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** Game observations and inputs for mashing through dialog/cutscenes. *)

val mash_until_overworld :
  game_steps ->
  b_after_a:bool ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Mashes A (and B when [b_after_a]) until pressing X opens the main menu, then
    closes the menu with B. *)
