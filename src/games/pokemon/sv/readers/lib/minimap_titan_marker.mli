(** Reader: a Titan's objective marker on the minimap (an orange hexagon with a
    white exclamation mark over a green-ringed icon), and the bearing and
    distance from the player (the minimap's centre) to that icon. The marker is
    a fixed spot in the ground the Titan roams, not the Titan itself (Great
    Tusk, console A, 2026-12-12), and shows only within the minimap's radius: it
    tells that the player is in that ground. Under the radar's beam the hexagon
    turns yellow and reads in part or not at all. GamePilot's own: the fork has
    no such reader. *)

val template : string
(** ["src/games/pokemon/sv/assets/templates/titan_marker.png"] from the repo
    root: the hexagon's blob in this filter's range, cut from a 1080p capture.
*)

val id : string
(** Probe id (["sv.minimap_titan_marker"]). *)

val probes : picture:Wire.box -> template:string -> Wire.probe_spec list
(** The [core.find@1] probe over {!Minimap_destination_marker.box}. *)

val read : Effects.measurements -> Minimap_gym_icon.icon option
(** The Titan's icon under the best-scoring hexagon; [None] when no blob is the
    hexagon or the probe is missing. *)
