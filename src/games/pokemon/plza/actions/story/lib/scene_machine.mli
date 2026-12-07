(** A story scene pressed through to its end: ported from
    PokemonLZA_AutoStorySceneMachine.cpp with the configs the fork's story
    scenes use, its classes, presses and timings. Each read (every 250 ms) is
    classed (a battle, a fade, a choice, text, a card, a sign of control, or
    anything else) and takes its press; the [config] says which classes end the
    scene. The option to press A first is the caller's
    ({!Plza_walk.Talk_prompt.press_through}). "Mission complete" has no reader
    yet: it reads as a screen no detector reads (A, as for the card). *)

type config = {
  end_on_black_fade : bool;  (** a black fade ends the scene *)
  stop_at_choice : bool;  (** a choice box ends the scene, unanswered *)
  stop_at_battle : bool;
      (** the fork's battle start: ends on the battle HUD, with the lock-on *)
  end_at_battle : bool;
      (** the fork's end at a battle, which its action table
          (PokemonLZA_AutoStoryActionTable.cpp) sets with a story battle ahead
          in the checkpoint, for every scene but a battle's start *)
  button : Wire.button;  (** A or B: the plan's [button] (A when absent). *)
  start_window_ms : int option;
      (** the fork's start window: control before any scene waits for one this
          long, then fails [scene_never_started] *)
}
(** How a scene ends and which button it takes. *)

val default : config
(** A, no stop at a choice or a battle, no end at a battle or on a black fade:
    the plain [scene]. *)

val run : Steps.game_steps -> string -> config -> Steps.outcome
(** [run steps label config]; [label] names it in the log ("scene"). *)
