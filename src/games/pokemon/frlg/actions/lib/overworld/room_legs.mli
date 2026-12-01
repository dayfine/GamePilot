(** A walk through a room with no map in the map set, by counted steps: each leg
    turns to its direction, steps its tiles one tap a tile (a wall or a person
    in the way takes a tap and no step), and a warp on its last step is waited
    out. Moved from {!Lift_ride} (its failure code and log now name no lift),
    ported from the fork's room legs
    (Programs/AutoStory/PokemonFRLG_AutoStoryRooms: [walk_room_legs()]).

    Where it differs from the fork: a black fade is the fade reader's, and a dim
    warp's end is the middle of the screen changing from before the step and
    then holding still ({!dim_warp_change}). *)

(** How the leg's last step's warp shows. *)
type warp =
  | No_warp  (** No warp. *)
  | Fade  (** A black fade (a door or a mat). *)
  | Dim  (** A scene that only dims (the lift's way out). *)

type leg = {
  direction : Grid_geometry.Direction.t;  (** The way the leg goes. *)
  tiles : int;  (** Its steps; 0: a turn to face [direction]. *)
  warp : warp;  (** The warp its last step takes. *)
}
(** A straight piece of a room's walk. *)

val leg : ?warp:warp -> Grid_geometry.Direction.t -> int -> leg
(** A leg, with no warp unless given. *)

val dim_warp_change : float
(** How far (the three channels' summed change) the middle of the screen moves
    from before the step into a dim warp for the scene to count as gone: 30. *)

val walk_leg :
  log:(string -> unit) -> Grid_geometry.Direction.t ref -> leg -> unit
(** One leg from the player facing [!facing]: a turn tap first when the leg
    turns (or is a turn), then its step taps, then its warp waited out; leaves
    [facing] the leg's direction. Fails as [no_warp_fade], [fade_stuck] or
    [dim_scene_stuck]. *)
