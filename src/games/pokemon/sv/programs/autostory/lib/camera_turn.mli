(** The fork's camera turn by the minimap's N
    (Inference/Overworld/PokemonSV_DirectionDetector.cpp): turn the camera with
    the right stick until the minimap's N ({!Sv_readers.Radar_north}) puts the
    camera within 0.0105 rad of a heading. At most 20 pushes: each sideways
    (left to turn clockwise), held the gap times 640 ms per radian (320 once
    within 0.05), 64 ms at least, then 800 ms centred, pushed 1 over the push's
    number (0.5 over once within 0.05), 0.117 at least. When the N first reads
    within 0.1 of north, the minimap may be locked north-up: a push left 800 ms,
    and if it still reads north, the minimap is unlocked ([unlock_minimap]) and
    the count starts again. After 20 pushes it stops where it is, as the fork's
    does.

    Where it differs: a heading is given in compass degrees, clockwise from
    north (90 east, 270 west), as PLZA's turns take theirs; the fork gives the
    N's angle in radians, which runs the other way (0.40 there is 337.08 here).
    The pushes are the fork's, worked out from the N's angle. The fork stops
    when the N does not read; here an objective marker in the target's direction
    may hide it (the Academy's, facing north from its flypoint): a turn whose N
    vanishes right after a push toward the target has arrived, and a turn whose
    N never read nudges the camera clockwise once (400 ms) and reads again. A
    wild Pokémon's icon on the N turns with it, so an N still hidden after the
    nudge is read again after 1 s, up to 3 times, before the turn fails. *)

type game_steps = {
  read_north : unit -> float option;
      (** {!Sv_readers.Radar_north.read} on the latest frame: the N's angle. *)
  read_north_by_map : unit -> float option;
      (** The N's angle from the minimap matched against the map near the player
          ({!Sv_readers.Minimap_heading.read}), for an N the nudge and the waits
          did not uncover; [None] where no map is known. *)
  submit : Sv_actions.Story_input.submit;
  unlock_minimap : unit -> (unit, Engine_run.Failure.cause) result;
      (** The fork's unlock: the map opened, the right stick's click twice, B,
          then B until the overworld. *)
  log : string -> unit;
}
(** What turning reads and does in the game. *)

val face :
  game_steps -> heading_deg:float -> (unit, Engine_run.Failure.cause) result
(** [face steps ~heading_deg]: the camera faces [heading_deg] (compass degrees,
    clockwise from north); [direction_unread] when the N does not read. *)

val gap : current:float -> target:float -> float
(** The turn from [current] to [target], in (-pi, pi]. *)

val recenter : game_steps -> unit
(** L (160 ms, then 800 ms): the camera swung behind the player, for a walk's
    [recenter]. Not the fork's turn: 02.05-olive-roll-trainer-1 pressed it by
    hand before its rides. *)
