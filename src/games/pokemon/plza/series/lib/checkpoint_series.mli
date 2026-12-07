(** A PLZA program's checkpoints on the Switch, each run its own daemon
    (Live_run.Series_daemons, so the watch page keeps its URL across runs) and
    run folder, as FireRed's but without save states or an in-game save: PLZA
    saves by autosave. Within a run ({!Run_attempts}), an attempt found off its
    start reloads once and checks again, and a plan's [retries] reload and try
    again. A passing checkpoint hands the console to the next one as it ends.
    What each attempt does on the console is the program's ({!program}). *)

type attempt =
  log:(string -> unit) ->
  picture:Wire.box ->
  reload:bool ->
  save_end:bool ->
  Watch_report.t ->
  Plza_engine.Plan.t ->
  Run_attempts.outcome
(** One attempt of a plan, in its daemon's session: [picture] is the game
    picture, [reload] that it goes back to the latest autosave first, [save_end]
    that a passing end is saved ([--save-after-pass]); it ends the report's
    watch run. An exception it lets out fails the attempt. *)

type program = {
  check_plans : Plza_engine.Plan.t list -> (unit, string) result;
      (** The series' plans checked, in run order, before the console moves. *)
  with_end_place :
    next:Plza_engine.Plan.t option ->
    Plza_engine.Plan.t ->
    (Plza_engine.Plan.t, string) result;
      (** The plan with its end place in its postconditions, from the plan after
          it in the folder ([None] after the last): plza.autostory's is its own
          [place], else the next checkpoint's start signature. *)
  daemon_flags : string list;
      (** Its daemons' flags before the user's (plza.autostory's keep-awake
          stick). *)
  initial_screen : Plza_engine.Plan.t -> Switch.Initial_screen.expectation;
      (** What screen the console must show before an attempt starts (checked by
          {!Switch.Initial_screen.check} on cold starts, retries, later trials,
          and reloads; skipped when continuing directly from a passing
          checkpoint without a reload). *)
  wake_screen : bool;
      (** Whether each attempt wakes the screen first ({!woken}). Every PLZA
          game program does; pokemon_home.bank-plza does not: it may start on
          the Switch's HOME menu, where no stick wake has been tried on the
          console, and its daemons' keep-awake is the B button. *)
  attempt : attempt;
}
(** What a program's runs do. *)

val woken : attempt -> attempt
(** The attempt after the screen is woken ({!Switch.Stick_wake}): an idle
    console dims its screen, and a dimmed frame reads as nothing. {!run_series}
    wakes it after {!Switch.Initial_screen.check} and before the attempt reads
    anything, so no program wakes the screen itself. *)

val keepawake_stick : string list
(** [--keepawake-key RStickNudge]: the daemon keeps PLZA's console awake with
    the right stick, as its default B backs out of PLZA's new-game menus. A
    [--keepawake-key] given on the command line comes after, and the daemon
    takes the last. *)

val each_plan :
  (Plza_engine.Plan.t -> (unit, string) result) ->
  Plza_engine.Plan.t list ->
  (unit, string) result
(** A [check_plans] of one check per plan, in order: the first [Error]. *)

val next_id : string -> string list -> string option
(** The checkpoint after [id] in a folder's run order, if any. *)

val no_end_place :
  next:Plza_engine.Plan.t option ->
  Plza_engine.Plan.t ->
  (Plza_engine.Plan.t, string) result
(** A [with_end_place] for a program whose plans promise no end place: the plan
    unchanged, so each runs its events. *)

val load_plan : plan_dir:string -> string -> (Plza_engine.Plan.t, string) result
(** The plan [<plan_dir>/<id>.plan.json], decoded. *)

val load_title : plan_dir:string -> string -> (string * string, string) result
(** Loads [<plan_dir>/<id>.plan.json] and returns [(checkpoint_id, title)] for
    guide tables. *)

val failed :
  ?repeats:bool -> ?off_start:bool -> string -> string -> Run_attempts.outcome
(** [failed at reason]: a failed attempt; [repeats] and [off_start] false unless
    given. *)

val run_series :
  program ->
  program_fields:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** The checkpoints --from to --to of [plan_dir], each run until the policy
    decides, every plan loaded, checked and given its end place first. A
    checkpoint's first run starts where the console is unless its plan says
    [reload_when_chained]; later runs reload. [Ok 1] when one stopped. *)
