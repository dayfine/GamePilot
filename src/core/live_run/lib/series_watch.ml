(* A checkpoint series' record (Series_record) where the hub reads it,
   [<registry>/series/<id>.json], rewritten whole at each change; nothing
   without a watch page. *)

type watched = { registry : string; mutable record : Series_record.t }
type t = watched option

(* rw-r--r--: the record. *)
let file_perm = 0o644

let file ~registry id =
  Filename.concat (Filename.concat registry "series") (id ^ ".json")

(* Written aside, then renamed: the hub never reads half of it. *)
let write w =
  let path = file ~registry:w.registry (Series_record.id w.record) in
  Run_record.make_dirs (Filename.dirname path);
  let aside = path ^ ".new" in
  Out_channel.with_open_gen [ Open_wronly; Open_creat; Open_trunc; Open_binary ]
    file_perm aside (fun out ->
      Yojson.Safe.to_channel out (Series_record.to_json w.record);
      Out_channel.output_char out '\n');
  Sys.rename aside path

let update t f =
  Option.iter
    (fun w ->
      w.record <- f w.record;
      write w)
    t

let current_sequence : Series_record.sequence_step option ref = ref None

let with_sequence step f =
  let prev = !current_sequence in
  current_sequence := Some step;
  Fun.protect ~finally:(fun () -> current_sequence := prev) f

(* "<date>-<from>-<to>-<pid>" normally, or "<seq_id>-<step>" inside a sequence
   so repeated iterations of the same program never overwrite each other. *)
let series_id (info : Run_record.info) pid = function
  | Some (s : Series_record.sequence_step) ->
      Printf.sprintf "%s-%d" s.seq_id s.step
  | None ->
      Printf.sprintf "%s-%s-%s-%d" (Run_record.date ()) info.from_id info.to_id
        pid

let started (watch : Daemon_process.watch) info ~mode ids =
  let pid = Unix.getpid () in
  let sequence = !current_sequence in
  let record =
    Series_record.create
      ~id:(series_id info pid sequence)
      ~pid ?sequence info ~mode ~started_ms:(Run_record.now_ms ()) ids
  in
  let w = { registry = watch.registry; record } in
  write w;
  w

let start watch info ~mode ids =
  Option.map (fun w -> started w info ~mode ids) watch

let id t = Option.map (fun w -> Series_record.id w.record) t
let run_started t run ~n = update t (fun r -> Series_record.begin_run r run ~n)

(* The endings of runs inside the innermost {!with_endings}, newest first. *)
let ending_sink : Run_record.ending list ref option ref = ref None

let with_endings f =
  let prev = !ending_sink and sink = ref [] in
  ending_sink := Some sink;
  let result = Fun.protect ~finally:(fun () -> ending_sink := prev) f in
  (result, List.rev !sink)

let run_ended t run ending =
  Option.iter (fun sink -> sink := ending :: !sink) !ending_sink;
  update t (fun r ->
      Series_record.end_run r run ending ~now_ms:(Run_record.now_ms ()))

let finished t ~passed =
  update t (fun r ->
      Series_record.finish r ~passed ~now_ms:(Run_record.now_ms ()))
