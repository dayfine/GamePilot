open Json_fields

type json = Yojson.Safe.t

type entry = {
  pid : int;
  port : int;
  listen : string;
  backend : string;
  run_folder : string;
  checkpoint : string;
  started_ms : int;
}

let what = "watch registry entry"

(* Last field first, as the record expression this replaces read them, so the
   first error is the same. *)
let of_json j =
  let* started_ms = int_field what "started_ms" j in
  let* checkpoint = string_field what "checkpoint" j in
  let* run_folder = string_field what "run_folder" j in
  let* backend = string_field what "backend" j in
  let* listen = string_field what "listen" j in
  let* port = int_field what "port" j in
  let+ pid = int_field what "pid" j in
  { pid; port; listen; backend; run_folder; checkpoint; started_ms }

type summary = { run : Watch_run.t option; plan : Watch.plan option }

let present name j =
  let+ v = field_opt "summary" name j in
  match v with None | Some `Null -> None | v -> v

(* [plan] first, as the record expression this replaces read it. *)
let summary_of_json j =
  let* plan = present "plan" j in
  let* plan = map_option Watch.plan_of_json plan in
  let* run = present "run" j in
  let+ run = map_option Watch_run.of_json run in
  { run; plan }
