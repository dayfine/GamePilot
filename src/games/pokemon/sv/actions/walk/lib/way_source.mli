(** Where a walk gets the way to run now, while it runs: a leg's landmarks, a
    list of places on a map, the middle of a street. The walker that asks
    ({!Dodge_sticks}) knows none of these, and meets battles, wild Pokémon and
    rocks by itself. GamePilot's own. *)

type asked = {
  t_ms : float;  (** the picture on screen *)
  sent : Sent_sticks.t;
      (** the walk's sticks so far, a dodge's turns in them *)
  battles : int;  (** fled so far: each moved the player and the camera *)
  in_battle : bool;
      (** one more has just begun, and the game waits: the answer is not used,
          but what is worked out now is ready when the walk goes on *)
  stands_since : float option;
      (** the ground in the picture is still since then, though the sticks push:
          a rock holds the player *)
}
(** What the walker knows. *)

type way = {
  moves : Sv_rules.Walk_args.stick_move list;
      (** as the walk's own way has them; a dodge turns them *)
  worked_out : Stretch_start.worked_out;
      (** from which picture, and for the start at which time *)
}
(** A stretch of sticks, for some seconds. *)

(** What a source says to one picture. *)
type answer =
  | Nothing_new  (** what runs is right, or the answer is still worked on *)
  | Unknown of string
      (** why the picture tells no way; the walk goes on along what runs *)
  | Run of way  (** in the place of what runs, from its start on *)
  | Give_up of string  (** not known for too long: the walk fails, for this *)

type t = asked -> answer
(** Asked at each picture of the overworld, several times a second. It must
    answer at once and take no step in the game: one that needs longer answers
    [Nothing_new] until it is ready, then with the way from the old picture. *)
