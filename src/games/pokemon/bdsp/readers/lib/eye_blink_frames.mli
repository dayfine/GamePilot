(** Finds the player's blinks in a capture of the pixels around the eye, before
    any template exists. A pixel's change ({!Eye_change_maps}) counts only above
    twice its typical change (its median over frames spread through the
    capture), so an edge the player's sway keeps moving does not; a frame whose
    change, averaged over the 12x12 window where it is largest (about the iris),
    stands well above the frames' typical change is a closed eye. Runs of two
    such frames or more, at most 0.4 s long, are blinks, and blinks within 0.55
    s are one roll (a double blink), as {!Bdsp_rng.Blink_extraction} groups
    them.

    The player blinks on the NPC tick (1.017 s, one roll per tick, about one in
    eight a blink, [PokemonBDSP_BlinkModel.h]), so the gaps between rolls are
    whole ticks: anything else (a dialog's animation, the camera) is not the
    eye, and the capture is refused. Not a port: the fork's player-eye templates
    were cut by hand (issue #423). *)

type run = { first : int; last : int }
(** A blink: the indices of its first and last closed frame. *)

type found = {
  runs : run list;  (** every blink, in order *)
  rolls : float list;  (** each roll's first closed frame, seconds *)
}
(** The blinks found in a capture. *)

val find : Eye_change_maps.t -> found
(** The blinks in the capture, in order. *)

type spot = { change : float; x : int; y : int }
(** A place where a frame changes: a square window's mean change above the
    pixels' typical change, and its top-left corner. *)

val spots :
  ?side:int -> count:int -> apart:int -> Eye_change_maps.t -> spot list array
(** Each frame's [count] places of largest change, largest first, each at least
    [apart] pixels from the larger ones; none for a frame with no change map. A
    place is a [side]-square window, by default 12 (about the iris at 1080p):
    {!find} looks at each frame's largest. *)

val closed_threshold : float array -> float
(** The change above which a frame is closed, from the frames' largest changes:
    well above their typical one. *)

val blinks : Eye_change_maps.t -> bool array -> found
(** The blinks of the frames marked closed: runs of two or more, at most 0.4 s
    long, grouped into rolls. *)

val min_rolls : int
(** 2: the rolls a capture must hold. *)

val check_rolls : found -> (unit, string) result
(** [Ok] when the capture holds two rolls or more and, for one tick between
    1.010 and 1.025 s (the game's 1.017 s as the capture's clock measures it),
    every roll lies within 0.15 tick of one grid of ticks and no two share a
    tick; else an [Error] saying what was seen. *)
