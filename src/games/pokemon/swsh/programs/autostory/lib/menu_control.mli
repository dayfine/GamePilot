(** Sword and Shield X menu, free-control check and manual Save actions. *)

type screen = {
  main_menu : bool;  (** The red X menu is on screen. *)
  save_screen : Swsh_readers.Save_screen.t;  (** Save screen state. *)
  y_comm_icon : bool;
      (** The Y-Comm icon of free control is on screen
          ({!Swsh_readers.Y_comm_icon}). *)
}
(** Menu and save observations read from one frame. *)

type game_steps = {
  read_screen : unit -> screen;  (** Read the current menu/save state. *)
  submit : Wire.command list -> unit;
      (** Send inputs and wait for completion. *)
  now : unit -> float;  (** Current monotonic time in ms. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** Game observations and inputs for menu operations. *)

val open_menu : game_steps -> (unit, Engine_run.Failure.cause) result
(** Presses X until the red main menu appears. *)

val close_menu : game_steps -> (unit, Engine_run.Failure.cause) result
(** Presses B until the red main menu closes. *)

val confirm_control : game_steps -> (unit, Engine_run.Failure.cause) result
(** Proves free overworld control: by the Y-Comm icon when it is on screen, else
    by opening the X menu and closing it with B. *)

val save_game : game_steps -> (unit, Engine_run.Failure.cause) result
(** Opens the X menu if needed, presses R for Save, confirms with A, and waits
    until saving finishes and returns to the overworld. *)

val enter_save : game_steps -> (unit, Engine_run.Failure.cause) result
(** Waits for the title screen after game launch, pulses A to load the in-game
    save, and confirms overworld control by opening and closing the X menu. *)

val use_potion : game_steps -> (unit, Engine_run.Failure.cause) result
(** Opens the X menu, navigates to the Bag's first Medicine item (Potion),
    applies it to the lead Pokémon, resets the X menu cursor, and returns to the
    overworld. *)
