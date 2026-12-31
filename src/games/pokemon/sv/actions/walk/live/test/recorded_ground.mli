(** Ground that console walks ran on: where it is rock and where it drops, and
    what the walks' pictures showed from where they were taken. Places are in
    seconds of running from the walks' start, as
    {!Sv_overworld_sim.Sim_world}'s. *)

module World = Sv_overworld_sim.Sim_world

type t

val read : string -> t
(** From a file: [ground] has the surface by rows of square cells, a row its
    runs ([12.3#5D]: 12 open, 3 of rock, 5 over an edge), then the huts' place,
    how far battles turned the camera, and [walks], each with the console [run]
    it came from (not read) and its pictures one by one, the [sights] as
    picture, left end, right end, and [close_ahead] the ground's shape in 25
    ways from left to right, each its first letter ([c]lear, [B]locked, [D]rop,
    [E]dge, [u]nseen) and how far in tenths of a second, counted from ["0"] on
    in ASCII; empty when nothing was read. *)

val surface : t -> World.vec -> World.surface
(** Rock and edges are kept only where the walks' pictures showed them; the rest
    is open. *)

val huts : t -> World.vec
(** Where the walks ended. *)

val turned_by_a_battle : t -> Random.State.t -> float
(** How far one battle of the walks turned the camera, in degrees. *)

type look
(** A picture of a recorded walk. *)

val look :
  t -> Random.State.t -> after:look option -> World.vec -> camera:float -> look
(** What a player here sees, the camera at this heading: mostly the picture that
    followed [after] in its walk while it still fits, or else one of the six
    taken nearest to here. The ground close ahead is another picture's: one
    taken where rock and edges lay about as they do here. *)

val is_known : t -> World.vec -> bool
(** Whether a walk came near enough to tell where rock and edges are here. *)

val shows : look -> believed:float -> at_ms:float -> Sv_ways.Way_shown.t
(** What it shows, as if taken then, to a walk that believes the camera's
    heading is [believed]. As on the console, a heading is this one and how far
    to its side the thing is seen, so a turn that the walk did not see moves
    them all. Where no walk looked this way from here, only the ground underfoot
    and close ahead shows. *)

val random_place : t -> Random.State.t -> World.vec
(** Where one of the pictures was taken. *)
