(** Deadlock-free multi-console claim acquisition
    (docs/design/Multi-Console-Programs.md, "Deadlock-free claims").

    Acquires console claims in canonical lexicographic order by claim key so
    concurrent runs cannot deadlock, rolls back already-taken claims in reverse
    order on any conflict, and releases all claims together on exit. *)

type slot_request = {
  slot : string;  (** Logical slot label (e.g. ["left"], ["host"]). *)
  backend : Daemon_process.backend;  (** Backend this slot drives. *)
}
(** One console slot requested for a coordinated multi-slot job. *)

type held_slot = {
  slot : string;  (** Logical slot label matching the request. *)
  claim_key : string option;
      (** Claim key held for this slot, or [None] for a dry run. *)
  target : Daemon_process.target;
      (** Daemon target bound to the held claim, attached session, or dry run.
      *)
}
(** One acquired console slot passed to a coordinated multi-slot body. *)

val canonical_order :
  Console_config.t -> slot_request list -> (string * slot_request) list
(** Non-dry-run requests paired with their claim keys and sorted
    lexicographically by claim key for deadlock-free acquisition. *)

val any_stop_requested : held_slot list -> bool
(** [true] when any held slot's target has been asked to stop. *)

val ask_all_stop : owner:string -> held_slot list -> unit
(** Asks every held slot's target to stop, recording [owner] as the requester.
*)

val with_targets :
  ?root:string ->
  ?consoles:Console_config.t ->
  ?attach:bool ->
  ?daemon:string ->
  ?keep_session:bool ->
  ?session_steps:Console_hold.session_steps ->
  ?args:string list ->
  slot_request list ->
  kind:Console_claim.Claim_record.kind ->
  id:string ->
  busy:(string -> 'a) ->
  (held_slot list -> 'a) ->
  ('a, string) result
(** Acquires holds in canonical key order, runs the body in request order, and
    releases on exit. With [attach=true] and [kind=Run], configured Switch
    captures attach via {!Run_slot}; other slots take claims. Calls [busy] after
    rollback on conflict. *)
