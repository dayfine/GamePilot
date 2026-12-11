(** Sequence catalog discovery, state inspection, and launch/resume argv
    builders for [gamepilot ui] (design: [docs/design/Program-Sequences.md]). *)

type launch_request = {
  console_id : string;  (** Configured console id from [consoles.json]. *)
  file : string;  (** Repo-relative or absolute path to [.sequence.json]. *)
  options : (string * string) list;  (** Sequence [--options KEY=VALUE] pairs. *)
}
(** A [POST /api/sequences] request to start a multi-program sequence. *)

type resume_request = {
  console_id : string;  (** Configured console id from [consoles.json]. *)
  after : int option;  (** Optional [--after STEP] to mark a step done. *)
}
(** A [POST /api/sequences/<seq_id>/resume] request. *)

val decode_launch : Yojson.Safe.t -> (launch_request, string) result
(** Decodes a [POST /api/sequences] JSON body. *)

val decode_resume : Yojson.Safe.t -> (resume_request, string) result
(** Decodes a [POST /api/sequences/<seq_id>/resume] JSON body. *)

val resume_id_of_path : string -> string option
(** Extracts [seq_id] from [/api/sequences/<seq_id>/resume]. *)

val list_json : runs_dir:string -> Yojson.Safe.t
(** JSON payload for [GET /api/sequences]:
    [{"catalog": [...], "sequences": [...]}]. *)

val build_launch_argv :
  gamepilot:string ->
  ?listen:string ->
  runs_dir:string ->
  console:Console_config.console ->
  launch_request ->
  (string * string list, string) result
(** Validates [launch_request] (loading, expanding, and checking the sequence)
    and returns [(sequence_id, argv)] for
    [gamepilot run FILE.sequence.json ...]. *)

val build_resume_argv :
  gamepilot:string ->
  ?listen:string ->
  runs_dir:string ->
  console:Console_config.console ->
  seq_id:string ->
  resume_request ->
  (string list, string) result
(** Validates that [seq_id] exists and is resumable under [runs_dir], and builds
    the [gamepilot run --resume SEQ_ID ...] argv. *)
