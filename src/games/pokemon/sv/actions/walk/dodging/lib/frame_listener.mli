(** Something beside a walk that gets every frame of its races, and takes no
    part in when a batch of sticks ends ({!Sv_walk_live.Live_dodge_race}).
    GamePilot's own. *)

type walk = {
  estimate : Sv_place.Walk_estimate.t ref;
      (** the walk's own; that a battle let go of the sticks is told to it only
          after [ended] *)
  course : t_ms:float -> float option;
      (** the heading it runs in ({!Way_source.t}), as its batch begins *)
  downhill : bool;  (** {!Way_source.t}'s, as its batch begins *)
}
(** The walk that sends a batch. *)

type t = {
  begins : walk -> unit;  (** This walk sends a batch next. *)
  probes : unit -> Wire.probe_spec list;
      (** What it reads through the race, asked after every [begins]. *)
  saw : Effects.measurements -> unit;
      (** A frame, before the walk gets it. The session asks inside its own
          handler: no effect may be performed here. *)
  ended : unit -> unit;  (** The race of the batch is over. *)
}
(** What it is told of each race, in this order. *)
