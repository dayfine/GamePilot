(** Reader: an objective's marker on the minimap (an orange hexagon with a white
    exclamation mark over the objective's icon), for any objective: a Gym, a
    Star base, a Titan, a person. Gives the bearing and distance from the player
    (the minimap's centre) to that icon; a Titan's is a fixed spot in the ground
    it roams, not the Titan itself. Under the radar's beam the hexagon reads in
    part or not at all; shrunk at the rim, its icon reads about 20 px too far
    out. GamePilot's own: the fork has no such reader. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/objective_marker.png"] from the repo
    root: the hexagon's blob in this filter's range, cut from a 1080p capture.
*)

val id : string
(** Probe id (["sv.minimap_objective_marker"]). *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The [core.find@1] probe over {!Minimap_destination_marker.box}. *)

val max_score : float
(** 68: a blob scoring this or more is not the hexagon (the destination flag
    scores 75 or more). *)

val read : Effects.measurements -> Minimap_gym_icon.icon option
(** The objective's icon under the best-scoring hexagon; [None] when no blob is
    the hexagon or the probe is missing. *)
