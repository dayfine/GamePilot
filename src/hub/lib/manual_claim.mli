(** What a console's claim means for driving it by hand
    (docs/design/Hub-Manual-Control.md, "How the hub reaches the daemon"): who
    may be driven, and whether a session's daemon is up. *)

(** How a person may take a console. *)
type takeable =
  | Session of string  (** drive the session with this ID, its daemon up *)
  | Free  (** nobody holds it: the hub starts a session *)

val takeable : string -> Console_claim.Claim.state -> (takeable, string) result
(** How console [id] may be taken; [Error] says why not: a run holds it, its
    session has no daemon up yet, or its claim cannot be read. *)

(** A session's daemon, as the claim says now. *)
type daemon =
  | Up of Console_claim.Claim_record.daemon  (** the session's daemon is up *)
  | Not_up  (** the session holds it with no daemon yet, or nobody does *)
  | Other_holder  (** someone else holds it now *)

val daemon : session:string -> Console_claim.Claim.state -> daemon
(** [Up] while session [session] holds the claim with a daemon, [Not_up] while
    it holds it without one or the console is Free, [Other_holder] once another
    holds it. *)
