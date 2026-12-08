(** Mash A/B through Sword and Shield dialog and cutscenes until X confirms free
    overworld control. *)

type screen = {
  main_menu : bool;  (** The red X menu is on screen. *)
  battle_slot : int option;
      (** Highlighted battle command slot (0=Fight, 1=Pokemon, 2=Bag, 3=Run). *)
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
  ?flee:bool ->
  game_steps ->
  b_after_a:bool ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Mashes A (and B when [b_after_a]) until pressing X opens the main menu, then
    closes the menu with B. When [flee] is true, navigates to Run (slot 3) on
    the battle menu up to twice before falling back to Fight (slot 0) for
    un-fleeable trainer battles. *)

val control_free : game_steps -> (bool, Engine_run.Failure.cause) result
(** One overworld probe, as {!mash_until_overworld} makes: presses X and looks
    for the main menu; when it opened, closes it with B and answers [true].
    Nothing else is pressed, so a screen where X opens nothing is left as it
    was. *)

val mash_until_battle :
  game_steps ->
  b_after_a:bool ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Like {!mash_until_overworld}, but stops as soon as the battle menu shows
    ([battle_slot <> None]) without touching it, so the battle is left to the
    next event. If control returns before the battle menu appears, closes the X
    menu and fails with [battle_not_started]. *)

val no_text_code : string
(** The failure code of {!talk} when A opens no dialog: [talk_no_text]. *)

val talk :
  ?until_battle:bool ->
  ?open_timeout_ms:int ->
  game_steps ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Presses A to talk to whoever the player faces; [talk_no_text] unless a
    dialog or fade opens within [open_timeout_ms] (default 2.5 s). Then mashes A
    to free control ({!mash_until_overworld}) or, when [until_battle], to the
    battle menu ({!mash_until_battle}). *)

val no_scene_code : string
(** The failure code of {!await_scene} when nothing opens: [scene_no_text]. *)

val await_scene :
  ?until_battle:bool ->
  open_timeout_ms:int ->
  game_steps ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** Like {!talk} without the A press: waits for a scene someone else starts,
    such as a trainer walking up; [scene_no_text] unless a dialog or fade opens
    within [open_timeout_ms]. *)
