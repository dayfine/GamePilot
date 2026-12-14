(** A talk pressed through to its Yes/No question, one look at a time: a choice
    box is the goal and gets a deliberate pick, never a blind A; a page of text
    gets the talk button; anything else is waited on. Ported from the fork's
    PLZA scene machine with the choice as its goal
    (PokemonLZA_AutoStorySceneMachine: [SceneMashGoal::CHOICE]).

    Where it differs: the screen the pick leads to ({!reading.past_choice}) also
    ends the talk once one of our presses went in, since that press can land on
    the box as it draws and take its default. *)

type reading = {
  choice : bool;  (** the choice box shows, its cursor read *)
  page : bool;  (** a page of text waits for the talk button *)
  past_choice : bool;  (** the screen the default answer leads to *)
}
(** One look at the screen during a talk toward a choice box. *)

(** Next action to take for a {!reading}. *)
type move =
  | Pick  (** answer the choice deliberately: cursor read, then confirm *)
  | Next_page  (** press the talk button *)
  | Answered  (** a press of ours took the default answer: done *)
  | Wait  (** look again *)

val move : pressed:bool -> reading -> move
(** The move for a look; [pressed]: a talk-button press of ours has gone in
    since the talk began. *)
