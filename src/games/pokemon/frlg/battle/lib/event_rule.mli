(** What {!Battle_steps}'s [next_event] does at each look: the one table from
    the screen to an answer. Pure: a state is a value, and each look returns the
    next one. Battle text is pressed through with B, never A, so B never answers
    YES. The fork's loop presses B on any text held 1.5 s
    (Programs/MailGlitch/PokemonFRLG_MailGlitchBattle.cpp); this one waits for
    the page's arrow. *)

type state
(** Per-look state carried across {!next} calls. *)

val start : at_ms:float -> state
(** Before the first look; nothing pressed yet, no battle seen. *)

val resume : seen_battle:bool -> leveled_up:bool -> at_ms:float -> state
(** Starts a new {!next} scan carrying over [seen_battle] and [leveled_up] from
    an earlier event in the same battle. *)

val seen_battle : state -> bool
(** Whether any battle screen has shown in this state. *)

val leveled_up : state -> bool
(** Whether a level-up stats window has shown in this state. *)

(** The answer to a look. *)
type step =
  | Report of Pokemon_battle.Battle.event  (** [next_event] returns this *)
  | Press of Wire.button  (** then look again *)
  | Look  (** nothing to do yet: look again *)

val next : state -> Battle_look.facts -> at_ms:float -> state * step
(** The state after a look taken at [at_ms] (daemon clock) and its answer. *)

val arrow_press_gap_ms : float
(** 0.5 s: a tap takes 0.4 s (140 ms held, 260 ms after), and the arrow is gone
    from the next frame, so a second B within this would hit the next page
    before its arrow. *)

val press_gap_ms : float
(** 1.5 s, as long as the fork waits on a held screen: a stray move menu's or
    bag's B, once the screen has held this long since the last press. *)

val stuck_text_ms : float
(** 6 s of battle text with no arrow, since the last press: something waits that
    no reader knows, so B. Not measured: longer than the move animations seen
    under their text on mGBA (about 3 s). *)

val over_after_ms : float
(** 3 s with no battle screen and no white text box: the fade out of a battle is
    shorter, a wild battle's text after RUN is a battle screen. The white box
    gets B every {!press_gap_ms}, as in the fork. *)
