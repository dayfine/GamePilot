(** The wild Pokémon a meadow walk has seen, kept on the ground along its line
    after they leave the view, with the speed each walks at. GamePilot's own.

    A place is ([along], [across]): seconds of running along the walk's line
    from the leg's start, and to its right. *)

type track = {
  along : float;
  across : float;
  hits : int;  (** sightings so far *)
  unseen_ms : float;  (** since the last *)
  moving : float * float;  (** its own speed along and across the line *)
  was : float * float;  (** where it stood [was_ms] ago, to measure that *)
  was_ms : float;
  timed : bool;  (** whether that speed has been measured yet *)
}
(** One Pokémon the walk has seen: where it stands, how sure, how it moves. *)

val standing : along:float -> across:float -> hits:int -> track
(** A track at a place, not moving. *)

val confirm_hits : int
(** Sightings a track needs to be believed. *)

val confirmed : track -> bool
(** Seen twice: a lone frame's blob is not acted on. *)

val seen : track list -> (float * float) list -> track list
(** The tracks after a frame's sightings at these places: one near a track is
    that Pokémon again (its speed measured), the others new tracks. *)

val moved : walk:float * float -> dt_ms:float -> track list -> track list
(** The tracks [dt_ms] on, each moved by its speed, with the walk now at [walk]
    (along, across): passed ones, and ones not seen again for long enough
    (sooner when the camera should show them), forgotten. *)

val ms_per_s : float
(** Milliseconds a second. *)
