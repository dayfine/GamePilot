(** A dodging walk on timed sticks: what of it changes, and the batch of sticks
    it runs in. GamePilot's own. *)

type state = {
  known : Known_on_plane.t;
      (** where the player is off the line, and the Pokémon *)
  ground : Dodge_ground.t;  (** the ground beside the walk *)
  wall : Sv_avoid.Wall_turn.t;
      (** the turn from a rock it is pressed against *)
  turn : Batch_turn.t;  (** the turn its sticks have, and the next *)
  stretch : Stretch_progress.t;  (** how far along its moves it is *)
  way : Next_way.t option;
      (** where it asks its way as it runs; none for one that is given whole *)
  battles : int;  (** the wild ones so far *)
}
(** All of a walk that changes, but for its {!Sv_place.Walk_estimate}. *)

type batch = {
  began_ms : float;  (** when its sticks started *)
  moves : Sv_rules.Walk_args.stick_move list;
      (** the stretch's, those played before the batch too *)
  sent : Sv_rules.Walk_args.stick_move list;
      (** the last of them, not turned: the batch's *)
  hold_ms : int;  (** how long those are *)
  plan_before : Sv_avoid.Planned_dodge.t;  (** the dodge as it began *)
  ground_before : Dodge_ground.t;  (** the ground as it began *)
}
(** A batch of its sticks: what stays the same until they are stopped or have
    run out. *)
