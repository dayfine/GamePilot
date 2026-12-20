(** The [daycare_decline_egg] game action: below Four Island's Day Care man's
    egg-waiting spot (on foot at (16, 15), facing north), talks to him and
    answers NO to both of his egg questions, so the egg is rejected and the lady
    gives the parents back (with an egg pending she sends the player to him: "My
    husband was looking for you."). He stands at (16, 14) only while an egg
    waited when Four Island loaded (pret
    FourIsland_EventScript_TrySetDayCareManPos); else the tile ahead is empty,
    the A starts no talk and nothing is answered. No args. New: the fork has no
    Day Care action. *)

val name : string
(** ["daycare_decline_egg"]. *)

type outcome =
  | Declined  (** He held an egg; both questions got NO. *)
  | No_egg  (** No talk started: he is at his usual spot, holding none. *)

type game_steps = {
  talk_to_man : unit -> bool;
      (** Facing north: A, and whether his lines showed. *)
  decline_egg : unit -> unit;
      (** In his lines: NO to "You do want it, yes?", NO to "I'll keep it... do
          you want it?", his last line, back to the overworld. *)
}
(** Game reads and actions {!decline} uses. *)

val decline : game_steps -> outcome
(** Talks to him and declines the egg when he holds one. *)

val describe : outcome -> string
(** The log line of an outcome. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** Registers ["daycare_decline_egg"]. *)
