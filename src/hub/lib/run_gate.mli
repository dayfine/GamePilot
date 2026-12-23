(** Who starts a run through the hub, and the scarce-run gate's say on it
    (.agents/rules/scarce-runs.md, "Any agent CLI: the check is at the
    resource"). A request with the hub's {!Person_token} is a person's: its run
    is marked [SCARCE_RUN_HUMAN=1] and not asked. Any other is an agent's: the
    hub asks the gate before its run on a console, as the run will, and answers
    403 with the gate's reason and fix when refused. *)

(** Who sent a request that starts or resumes a run. *)
type starter =
  | Person  (** It carried the hub's token: the hub's own page. *)
  | Agent of { launch : string option; stale_token : bool }
      (** Any other: the gate launch it names ({!launch_header}), and whether it
          sent a token not this hub's (a page from before a restart). *)

type t
(** The hub's token and how it asks the gate. *)

val create :
  ?ask:(env:string array -> command:string -> string -> Scarce_verify.answer) ->
  ?log:(string -> unit) ->
  Person_token.t ->
  t
(** [ask] defaults to {!Scarce_verify.ask}, [log] to [prerr_endline]. *)

val refusing : t
(** No person's token and a gate that refuses every agent's run on a console:
    the router's default, for tests that give none. *)

val launch_header : string
(** ["X-Scarce-Run-Id"]: the gate launch an agent's request is inside. *)

val starter : t -> header:(string -> string option) -> starter
(** Who sent a request, from its headers ([header name] is a header's value). *)

val embed_token : t -> string -> string
(** The hub's page with its token ({!Person_token.embed}). *)

val without_marks : string array -> string array
(** An environment without [SCARCE_RUN_HUMAN] and [SCARCE_RUN_ID]. *)

val inherited_env : unit -> string array
(** What the hub's children inherit of its environment: all but its scarce-run
    marks ({!without_marks}), since a run's come from its request. *)

val admit :
  t ->
  starter ->
  Console_config.t ->
  string list ->
  (string list, int * string) result
(** [admit gate starter consoles argv]: the environment entries the run [argv]
    ([gamepilot run ...]) gets, or [Error (403, why)] when the gate refuses it.
    An emulator run is never asked; when the gate cannot be asked the run goes
    on and the hub logs one line. *)
