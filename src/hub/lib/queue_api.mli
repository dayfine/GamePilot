(** The recent queue runs under a runs folder, for the hub's queue cards
    (docs/design/Queue-Runner.md, "The hub's queue card"). *)

val list_json : runs_dir:string -> claims_root:string -> Yojson.Safe.t
(** JSON payload for [GET /api/queues]:
    [{"queues": [...], "unreadable": [...]}], the runs last saved and any that
    holds a console, in {!Program_sequence.Queue_progress.in_order}'s order. A
    folder whose files are missing or do not parse is in [unreadable] with why.
*)
