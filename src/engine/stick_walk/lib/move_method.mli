(** The ways a game moves the player between two map points. Each is steered
    either by the stick, a hold toward a bearing that {!Map_leg} plans with the
    method's {!Move_physics.t}, or by a destination picked on the game's fly
    map, with no stick walk. Not in the fork: GamePilot's own, from
    docs/design/Waypoint-Movement.md. *)

(** One way to move. *)
type t =
  | Walk  (** The stick alone. *)
  | Run  (** The stick with the game's run button, or full tilt. *)
  | Ride  (** On a mount or a bike. *)
  | Ride_dash  (** A mount's or bike's faster pace. *)
  | Glide  (** Off the ground and steered by the stick: a glide or a hover. *)
  | Fly  (** A destination picked on the fly map. *)

(** How a method reaches a map point. *)
type steering =
  | Stick  (** Held toward a bearing, read again, corrected ({!Map_leg}). *)
  | Fly_map  (** Picked on the fly map; no leg to plan. *)

val steering : t -> steering
(** [Fly] picks; every other method is held on the stick. *)
