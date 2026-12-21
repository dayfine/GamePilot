(** The question a runner asks the scarce-run gate before an agent's run on a
    console (.agents/rules/scarce-runs.md, "Any agent CLI: the check is at the
    resource"): [sh dev/lib/scarce-run.sh verify], in the run's environment. No
    policy: which runs ask is Scarce_gate's, limits stay in the gate. When the
    script cannot be found or run, or gives another exit, the answer is
    {!Unasked} and the caller lets the run go on, saying so: a bug here must
    never stop every run on a console. *)

(** The gate's answer. *)
type answer =
  | Allowed  (** Exit 0: inside an open launch on the resource. *)
  | Refused of string
      (** Exit 3: the reason and the fix, as the script printed them. *)
  | Unasked of string  (** Why the gate could not be asked. *)

val script : string
(** ["dev/lib/scarce-run.sh"], from the repo root. *)

val run_id_env : string
(** ["SCARCE_RUN_ID"]: the gate launch a run is inside, which [verify] checks.
*)

val ask : ?env:string array -> command:string -> string -> answer
(** [ask ~command resource]: {!script} found from the working folder up, asked
    with [env] (default: this process's environment) for the run [command]
    (["gamepilot run"]) on [resource] (["console-a"]). *)

val ask_script :
  env:string array -> string -> command:string -> string -> answer
(** {!ask} with the script at the given path. *)
