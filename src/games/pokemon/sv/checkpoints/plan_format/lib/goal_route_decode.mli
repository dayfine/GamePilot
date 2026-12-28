(** A route's file and that of the ground it runs over ({!Sv_rules.Goal_route}).
    The route's has [read_by] (["maps"]), its [ground]'s name, [from] ([right],
    [ahead] and [heading]), [via] and [goal] ([right] and [ahead];
    ["level_after": true] on the one from which the ground is level to the end),
    [unplaced_s] and [described] ({!Described_route_decode}). The ground's has
    [maps], the id of the set it is drawn on (a digest of its files), and
    [hazards], each an [id], a [kind] and [points] of [[right, ahead]]. *)

type ground = { set : string; hazards : Sv_rules.Goal_route.hazard list }
(** What stands on an area's plane, and the set of maps that has this plane. *)

val ground : where:string -> Yojson.Safe.t -> (ground, string) result
(** [where] is the file, before each error's field: one missing, unknown or no
    number, or a hazard of another kind than ["rock"], ["drop"] or ["wall"] or
    with fewer than two points. *)

val route :
  where:string ->
  ground:(string -> (ground, string) result) ->
  Yojson.Safe.t ->
  (Sv_rules.Goal_route.t, string) result
(** [ground] reads the ground of this name; its error is the route's. Refused as
    well: a ground's name that is no {!is_file_name}, another [read_by], and
    level ground from two places on. *)

val is_file_name : string -> bool
(** Whether a route or a ground may have this name: of small letters, digits and
    ["-"], so it leads to no other folder. *)
