(** A run's folder under the runs folder and what goes in it: run.json at the
    start and with the result at the end, summary.txt, KEEP, the RESULTS.tsv
    row. Every run path writes through {!start} and {!finish}. *)

type t = { dir : string; name : string }
(** A run folder: its path and its name. *)

val date : unit -> string
(** Today, local: ["2026-11-23"]. *)

val time : unit -> string
(** Now, local: ["2026-11-23T21:57:22"]. *)

val make_dirs : string -> unit
(** The folder and its parents. *)

val create :
  runs_dir:string -> checkpoint:string -> mode:string -> (t, string) result
(** The first free [<date>-<checkpoint>-<mode>-<n>] folder, made (the runs
    folder too). A name is free when making it succeeds, so runs started at once
    each get a folder of their own. [Error] when a folder cannot be made. *)

val path : t -> string -> string
(** A file in the folder. *)

val write : t -> string -> string -> unit
(** Writes a file in the folder. *)

val append : t -> string -> string -> unit
(** [append t file text] adds [text] at the end of the run folder's [file]. *)

val run_log : t -> (string -> unit) * (unit -> unit)
(** A logger to stdout and story.log, and what closes it. *)

val copy_file : src:string -> dst:string -> unit
(** Copies binary file [src] to [dst], overwriting [dst] if present. *)

val modes : string list
(** The modes a folder's name may end in: testing, verification, from-event,
    preflight, single, run, bring-up. *)

val parse_name : string -> (string * string) option
(** ["<date>-<label>-<mode>-<n>"]: the label (a checkpoint, a program) and the
    mode, one of {!modes}. *)

(** What ran: a series' run, the pre-flight, one checkpoint, a one-shot program,
    the Switch's bring-up checks. *)
type kind =
  | Checkpoints  (** A checkpoint series run. *)
  | Checkpoint  (** A single checkpoint run. *)
  | Program  (** A one-shot program run. *)
  | Preflight  (** A pre-flight save check. *)
  | Bring_up  (** Switch bring-up verification checks. *)

val kind_name : kind -> string
(** Wire/JSON name for a {!kind} (e.g. ["checkpoints"], ["program"]). *)

type info = {
  kind : kind;
  program : (string * string) list;
      (** The registry's run fields (game, program, names, group); [] for no
          program. *)
  from_id : string;
  to_id : string;
  backend : string;
  options : (string * string) list;
      (** The program's options the run was given (gamepilot run --options,
          Run_options.pairs), defaults included, in the declaration's order;
          run.json's [options] object, left out when [[]]. *)
}
(** What run.json says of a run besides its outcome. *)

type ending = { result : string; at : string; reason : string }
(** [result]: pass or fail. *)

val outcome_of_run_json : Yojson.Safe.t -> (string * ending) option
(** A finished run's checkpoint and ending, read from its run.json; none while
    it has no [result] (the run goes on, or it died). *)

val now_ms : unit -> int
(** Unix ms. *)

val default_runs_dir : unit -> string
(** Where run folders go when no --runs-dir is given: $GAMEPILOT_RUNS, else
    [<home>/.local/share/gamepilot/runs] ({!Repo_io.Repo_files.data_dir}). *)

type run = {
  record : t;
  info : info;
  checkpoint : string;
  mode : string;
  started_ms : int;
  attempt : (int * int) option;
      (** Attempt [n] of [m] of a checkpoint run whose plan allows retries:
          run.json's ["attempt"] and ["attempts"]. *)
  events : (string * string) option;
      (** A partial run's first and last event (["#13 trade_chding"]), mode
          ["from-event"]: run.json's ["from_event"] and ["to_event"]. Such a run
          never verifies its checkpoint. *)
}
(** A started run. *)

val options_fields : (string * string) list -> (string * Yojson.Safe.t) list
(** [{!info.options}] as run.json and the series' record write them: one
    [options] object of strings; none for no option. *)

val run_json :
  ?kept_frames:string list ->
  run ->
  ended_ms:int ->
  ending option ->
  Yojson.Safe.t
(** run.json: without the end fields while [None]; [kept_frames] (the folder's
    {!kept_frames}, [[]] by default) as its ["kept_frames"] list of file names,
    left out when empty. *)

val kept_frames : t -> string list
(** The frames the run kept for good in its folder (Effects.keep_run_frame:
    [kept-*.png]), by name, sorted. *)

val start :
  ?attempt:int * int ->
  ?events:string * string ->
  runs_dir:string ->
  info ->
  checkpoint:string ->
  mode:string ->
  (run, string) result
(** The run's folder ({!create}) and its run.json. *)

val is_run : string -> bool
(** Whether a folder's name is a run's ({!parse_name}). *)

val finish : runs_dir:string -> run -> summary:string -> ending -> unit
(** summary.txt, KEEP on a failure or when the folder holds {!kept_frames},
    run.json with the result and the kept frames, the RESULTS.tsv row; then the
    folder's kept files copied to the kept folder and the runs folder's cleanup
    when it is due ({!Runs_gc.after_run}), which never fail the run. *)

(** Artifact saved on failure. *)
type save =
  | Frame  (** A PNG screenshot of the current frame. *)
  | State  (** An emulator save-state snapshot. *)

val failure_saves : save_states:bool -> (string * save) list
(** What a failed run saves in its folder: failure.png, the frame, and
    failure.ss, the save state, where the backend keeps states (mGBA; the Switch
    has none). *)

module Folder_facts = Folder_facts
(** What an old folder says of its run (gamepilot runs --backfill). *)

module Frame_sheet = Frame_sheet
(** A run's recorded frames, picked for a contact sheet (gamepilot runs frames).
*)

module Runs_gc_policy = Runs_gc_policy
(** What the runs folder's cleanup deletes (gamepilot runs gc). *)

module Runs_gc = Runs_gc
(** The cleanup on disk. *)

module Kept_files = Kept_files
(** The kept folder: what a run keeps beyond its folder. *)

module Disk_floor = Disk_floor
(** Free-space floor check for the runs folder. *)
