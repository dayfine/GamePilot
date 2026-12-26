(** Fleeing a wild battle that interrupted a walk: Run from the battle menu
    until the overworld is back, backing out of the move menu and through dialog
    with B, and choosing Run on the prompt a fainted lead brings up. A Run that
    brings the battle menu back 3 times is trapped, and the fight goes on with
    Tackle until the battle ends. A person's grey box off the overworld is the
    party blacking out ({!blacked_out}): the flee fails at once. *)

type screen = {
  dialog : bool;  (** {!Sv_readers.Dialog_box.read} other than [No_dialog]. *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown}. *)
  grey_box : bool;
      (** {!Sv_readers.Dialog_box.grey_box}: a person's light grey box, read
          from the same frame. A wild battle's own lines show on a dark band. *)
}
(** The screen facts a flee needs. *)

val story_screen : screen -> Story_walk.screen
(** The dialog and overworld facts alone. *)

type game_steps = {
  read_screen : unit -> screen;
  read_battle_slot : unit -> int option;
      (** {!Sv_readers.Battle_menu.read}: the selected slot, 0 Fight .. 3 Run.
      *)
  read_move_slot : unit -> int option;
      (** {!Sv_readers.Battle_move_menu.read}: the selected move, 0..3. *)
  read_next_pokemon_prompt : unit -> int option;
      (** {!Sv_readers.Next_pokemon_prompt.read}: the prompt's lit row, 0 the
          next Pokémon, 1 Run. *)
  submit : Wire.command list -> unit;
  now : unit -> float;
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What a flee reads and does in the game. *)

val run_slot : int
(** The battle menu's Run row. *)

val step_wait_ms : int
(** The wait between looks when no button is due, but for the shorter one after
    Run. *)

(** What a step off the battle menu did. *)
type off_menu =
  | Pressed_at of float  (** when a button was last pressed *)
  | Lead_fainted of int
      (** the faint prompt shows, this row lit; nothing pressed *)

val off_menu :
  ?wait_ms:int ->
  game_steps ->
  screen ->
  move:int option ->
  on_moves:Wire.button ->
  pressed_at:float ->
  off_menu
(** One step off the battle menu, [move] the move menu's read: [on_moves] on the
    move menu, B through dialog, and on a screen no reader knows for 5 s the
    faint prompt ([Lead_fainted]) or else B; before that a wait of [wait_ms],
    {!step_wait_ms} unless given. B does not leave the faint prompt. *)

val blacked_out : screen -> bool
(** A person's grey box off the overworld: in a wild battle, only the party
    blacking out. GamePilot's own: the fork reads a wipeout only when asked
    ([detect_wipeout], PokemonSV_WorldNavigation.cpp). *)

val blackout : game_steps -> ('a, Engine_run.Failure.cause) result
(** The [blacked_out] failure: the player is at a Pokémon Center, off the route.
*)

(** How a flee ended, back in the overworld. *)
type fled =
  | Fled  (** the lead still standing *)
  | Fled_fainted  (** after Run on the faint prompt: the lead fainted *)

val flee : game_steps -> (fled, Engine_run.Failure.cause) result
(** Runs until the overworld shows: [flee_failed] after 30 s,
    [trapped_fight_failed] when a trapped fight does not end in 90 s,
    [blacked_out] at once on {!blacked_out}. Run on the faint prompt when it
    shows ({!off_menu}). *)

val flee_fainted : game_steps -> int -> (fled, Engine_run.Failure.cause) result
(** {!flee} from the faint prompt, row [row] lit: Run at once (Down first from
    row 0). GamePilot's own: the fork stops when the lead faints
    (PokemonSV_WorldNavigation.cpp, PokemonSV_Battles.cpp);
    PokemonSV_SinglesBattler.cpp sends the next Pokémon in. *)
