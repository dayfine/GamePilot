(** Room in the party before the chain (Frlg_checkpoints.Make_room, --make-room
    MAP): the party read in a pre-flight run of 00-make-room's own; none needed,
    the chain runs as it is; else 00-make-room's plan, written to a plan folder
    of its own, runs first. *)

val write_plans :
  ?route:string ->
  plan_dir:string ->
  from_id:string ->
  string ->
  Frlg_checkpoints.Make_room.room ->
  (unit, string) result
(** Writes [00-make-room.plan.json] and copies the chain's resolved plans from
    [from_id] onward into a new folder, plus [routes/<route>.json] when [route]
    is set so the series preserves route order. *)

val with_room :
  ?route:string ->
  plan_dir:string ->
  from_id:string ->
  to_id:string ->
  string option ->
  Preflight_command.setup ->
  (string * string, string) result
(** The plan folder and first checkpoint the series runs: [plan_dir] and
    [from_id] without --make-room or when no room is needed, else 00-make-room's
    folder and id. The room is judged over [from_id] through [to_id] on [route]
    (default {!Plan_dir.route_of_options}). *)
