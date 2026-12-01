(** A command's hold on the console it drives (docs/design/Console-Control.md,
    "The console's claim"): the claim taken for the command's whole life, and
    the {!Daemon_process.target} its daemons start on. A dry run (a Switch with
    no controller board) drives no console and takes no claim. *)

val key : Console_config.t -> Daemon_process.backend -> string option
(** The console's claim key: the ID of the configured console with the same
    controller serial port (or mGBA port), else ["serial-<digest>"] for an
    unconfigured board, ["mgba-<port>"] for an unconfigured mGBA; [None] for a
    dry run. *)

val console_id : Console_config.t -> Daemon_process.backend -> string option
(** The ID of the configured console the backend drives, the one whose claim
    {!key} names: the console with the same controller serial port (or mGBA
    port). [None] for an unconfigured board or a dry run: no
    [GAMEPILOT_CONSOLE_ID] fallback. *)

val run_id : string -> string
(** A run's ID: [$GAMEPILOT_RUN_ID] when set (a detached run, its ID chosen by
    the command that started it), else the label and the local time,
    ["<label>-YYYYMMDD-HHMMSS"]. *)

val series_label : Run_record.info -> string
(** A series' label: its program's name, else its checkpoint range. *)

val with_target :
  ?root:string ->
  ?consoles:Console_config.t ->
  Daemon_process.backend ->
  kind:Console_claim.Claim_record.kind ->
  id:string ->
  busy:(string -> 'a) ->
  (Daemon_process.target -> 'a) ->
  ('a, string) result
(** Runs the body on the console's target, holding its claim meanwhile (its ID
    and how to stop it printed; under [root], default
    {!Console_claim.Claim.default_root}; consoles from [consoles], default
    [consoles.json]) and releasing it after, whatever happens; a run ends the
    console's keep-awake toggle, applying its own default. When another holder
    has the console, [busy] instead, with who holds it. [Error] when
    [consoles.json] cannot be read. *)

val busy_exit : string -> int
(** A command's [busy]: prints who holds the console and gives exit code 1. *)
