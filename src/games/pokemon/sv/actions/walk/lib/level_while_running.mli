(** Levels the camera of a walk that is led by a {!Way_source}, while it runs: a
    camera that looks down at grass shows no place to go on by. The horizon is
    brought to about mid-picture ({!Sv_nav.Camera_level}) by small pushes laid
    into the source's own sticks, each some time after the last; the way run
    stays the same. GamePilot's own. *)

type t
(** One walk's camera, and what its pictures showed. *)

val make : picture:Wire.box -> opening:Sv_rules.Walk_args.stick_move list -> t
(** [opening] is what the walk sets off with, before the source's first way. The
    camera is taken to look down as far as a plan's walk tilts it, until a
    picture tells its tilt. *)

val probes : t -> Wire.probe_spec list
(** To read while the sticks run, as seldom as the wild Pokémon are. *)

val saw : t -> Effects.measurements -> unit
(** Gets every picture, before the source is asked about it. *)

val tilt_read : t -> taken_ms:float -> float -> unit
(** A map told how far down the camera looks in the picture of this time. *)

val source : t -> Way_source.t -> Way_source.t
(** The source with the camera levelled: a new way has the push laid into it,
    and where there is none the last one goes on with it. Where grass fills the
    picture of a camera that looks far down, only once maps have read none for a
    while; and nothing in a battle, which sets the camera level itself. *)
