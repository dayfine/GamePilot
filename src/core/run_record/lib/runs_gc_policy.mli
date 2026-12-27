(** What the runs folder's cleanup deletes, decided from what each run folder
    holds and when its run ended; no I/O ({!Runs_gc} reads the folders and does
    it). A run's wire log is packed after [pack_s]; its bulk (frames/, its wire
    log) goes after [heavy_s], the whole folder after [folder_s]; what is worth
    keeping goes to the kept folder first. A folder whose run has no end is not
    touched; a run that recorded no result ends once its folder has gone quiet
    ({!end_of_idle}). *)

type ttl = { pack_s : float; heavy_s : float; folder_s : float; kept_s : float }
(** Seconds after a run's end before its wire log is packed, before its bulk
    goes, before its folder goes, and before its kept folder goes
    ({!kept_plan}). *)

val default_ttl : ttl
(** An hour to pack, two days for the bulk, fourteen for the folder, thirty for
    its kept folder. *)

val wire_log : string
(** ["wire.jsonl"]: a run's wire log, plain. *)

val day_s : float
(** Seconds in a day. *)

val idle_s : float
(** A day: how long nothing writes to a folder before its run is over. *)

val end_of_idle : now_s:float -> last_write_s:float -> float option
(** The end of a run that recorded no result (a console session, a run that
    died): its folder's last write, once that is {!idle_s} old; none while
    something may still be writing there. *)

val heavy_names : string list
(** A run folder's bulk: ["frames"], ["wire.jsonl"], ["wire.jsonl.gz"]. *)

val kept_names : string list -> string list
(** Of a run folder's entries, those the kept folder holds: kept-*.png,
    proof-*.png, failure.png and failure.ss, with run.json, summary.txt and KEEP
    beside them; none when the folder has nothing of the first four. Sorted. *)

val written_once : string -> bool
(** A kept or proof frame, or a failure's picture or state: a file its run
    writes once and nothing changes after, unlike the records beside it. *)

val pinned_names : string list -> string list
(** Of a run folder's entries, those a pinned kept folder holds: as
    {!kept_names}, and the records even with nothing else to keep. Sorted. *)

type folder = {
  name : string;
  ended_s : float option;  (** When the run ended; none while it has no end. *)
  entries : string list;  (** The names in the folder. *)
  saved : string list;  (** The names already in its kept folder. *)
}
(** A run folder, as the plan sees it. *)

(** What goes of a folder. *)
type drop =
  | Heavy of string list  (** These of its {!heavy_names}. *)
  | Whole  (** The folder and everything in it. *)

type step = {
  folder : string;
  save : string list;
      (** Copied to the kept folder first; the drop waits for them. *)
  drop : drop;
}
(** One folder's cleanup. *)

val plan : ttl -> now_s:float -> folder list -> step list
(** A step per folder that has something to delete, in the folders' order. *)

val pack : ttl -> now_s:float -> folder list -> string list
(** The folders whose plain wire log is to be packed, in their order: the run
    has its run.json and ended [pack_s] ago, its bulk does not go yet, and the
    folder has no packed log. *)

val evict_min_age_s : float
(** Six hours: a run that ended within them is not evicted for the budget. *)

type sized = {
  folder : folder;
  passed : bool;  (** Its run.json's result is a pass. *)
  heavy_bytes : int;  (** The size of its {!heavy_names}. *)
  bytes : int;  (** The size of the whole folder. *)
}
(** A run folder and its sizes, as {!evict} sees it. *)

val freed : step list -> sized list -> int
(** The bytes the steps free of these folders. *)

val evict :
  now_s:float -> excess:int -> planned:step list -> sized list -> step list
(** More steps, for a runs folder [excess] bytes over its budget after the
    [planned] ones: the bulk of runs that passed, then of the others, then whole
    folders, each oldest end first, until enough goes. Never a run with no end
    or one that ended within {!evict_min_age_s}. *)

val pin_name : string
(** ["PIN"]: the file a person leaves in a kept folder to keep it for good. *)

type kept = {
  of_run : string;  (** The kept folder's name: its run's. *)
  ended : float option;  (** When the run ended. *)
  holds : string list;  (** The names in the kept folder. *)
  run_there : bool;  (** The run's own folder is still in the runs folder. *)
}
(** A kept folder, as {!kept_plan} sees it. *)

val kept_plan : ttl -> now_s:float -> kept list -> string list
(** The kept folders that go, in their order: the run ended [kept_s] ago, its
    run folder is gone, and the folder holds a failure's picture or state, no
    kept or proof frame and no {!pin_name}. A folder with none of these, such as
    one made by hand, stays. *)
