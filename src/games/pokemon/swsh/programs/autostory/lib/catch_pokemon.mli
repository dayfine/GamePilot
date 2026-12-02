(** Throw Poké Balls in a wild battle until the Pokémon is caught and the
    overworld returns.

    Used in SwSh for the mandatory Galarian Slowpoke catch in Wedgehurst
    Station. Uses SwSh's [X] battle shortcut to open the Poké Balls pocket and
    presses [B] on dialogs and Pokédex screens so it never selects Fight. *)

type screen = Mash_control.screen
(** Screen state observed while catching. *)

type game_steps = Mash_control.game_steps
(** Screen and controller callbacks for catching a wild Pokémon. *)

val run :
  game_steps ->
  max_balls:int ->
  timeout_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** [run steps ~max_balls ~timeout_ms] interacts with a static encounter if not
    already in battle, throws up to [max_balls] Poké Balls via the [X] battle
    shortcut whenever the battle menu appears, clears post-catch dialogs and
    Pokédex registration, and returns [Ok ()] once [X] opens and closes the
    overworld main menu. *)
