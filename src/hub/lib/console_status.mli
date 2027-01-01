(** A configured console as the hub lists it ([GET /api/consoles]): its
    hardware's health, its claim and active run slot
    (docs/design/Console-Watch-Session.md, "The run slot, the lease and Stop"),
    and the run the hub or process table knows of. The Stop token is never
    shown. *)

type slot = {
  info : Live_run.Run_slot.info;  (** Active run-slot holder metadata. *)
  stop_asked_by : string option;  (** Owner who wrote [slot.stop], if any. *)
}
(** Active run slot as the hub and CLI read it. *)

val read_slot : root:string -> string -> slot option
(** Active run slot for [<root>/<key>] with any pending [slot.stop] owner, or
    [None] when the slot is free. *)

val slot_of_console : root:string -> Console_config.console -> slot option
(** Active run slot for a configured console under [root], or [None] when free
    or its ID is invalid. *)

val claim_json : Console_claim.Claim.state -> Yojson.Safe.t
(** ["state"]: ["free"], ["held"] or ["unreadable"]; when held, the holder's
    [kind] (["run"] or ["session"]), [id], [owner], [since_ms], [stop_asked_by]
    and [watch_port]; when unreadable, [error]. *)

val slot_json : slot option -> Yojson.Safe.t
(** JSON object for an active run slot ([kind], [id], [owner], [pid],
    [run_folder], [since], [stop_asked_by]), or [`Null] when free. *)

val busy_reason : ?slot:slot -> Console_claim.Claim.state -> string option
(** Short reason a console cannot accept a new launch (for HTTP 409), checking
    [slot] before the claim, or [None] when free. *)

val describe_state :
  ?occupant:Console_occupant.t ->
  ?slot:slot ->
  Console_claim.Claim.state ->
  string
(** One-line human status for [gamepilot console status], surfacing
    ["session, idle"], ["run <id>"] and ["driven by <owner>"] for session
    consoles with run slots. *)

val status :
  ?occupied:bool ->
  ?slot:slot ->
  claim:Console_claim.Claim.state ->
  ready:bool ->
  active:bool ->
  unit ->
  string
(** ["running"] for a [Run] slot, [Run] claim or hub-known run, ["hand"] for a
    [Hand] slot, ["session"] for an idle session, ["held"] for an unreadable
    claim, ["occupied"] for an outside app, else ["ready"] or ["offline"]. *)

val json :
  active_run:(Console_config.console -> Yojson.Safe.t option) ->
  claim:(Console_config.console -> Console_claim.Claim.state) ->
  ?slot:(Console_config.console -> slot option) ->
  keepawake:
    (Console_config.console -> Console_claim.Keepawake_toggle.toggled option) ->
  ?occupant:(Console_config.console -> Console_occupant.t option) ->
  Console_config.console ->
  Yojson.Safe.t
(** One console of [GET /api/consoles]: [id], [name], [ready], [status],
    [detail], [watch_port], [active_run], [claim], [slot], [occupant],
    [keepawake] and its backend's fields. *)

val disk_floor_line : Run_record.Disk_floor.status -> string option
(** Banner line for [gamepilot console status] when free space is below the warn
    or refuse floor; [None] when ok or unknown. *)

val disk_floor_json : Run_record.Disk_floor.status -> Yojson.Safe.t
(** JSON object ([status], [free_gib], [message]) for a disk-floor verdict,
    where [status] is ["ok"], ["warn"], ["refuse"], or ["unknown"]. *)

val disk_floor_for_runs_dir :
  ?free_bytes:(string -> (int64, string) result) ->
  ?getenv:(string -> string option) ->
  string ->
  Yojson.Safe.t
(** Evaluates the disk floor for [runs_dir] into {!disk_floor_json}, reporting
    ["ok"] without probing when [GAMEPILOT_DISK_FLOOR=off]. *)
