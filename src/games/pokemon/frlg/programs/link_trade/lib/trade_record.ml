let checkpoint = "link-trade"
let mode = "testing"
let story_file = "story.log"
let plan_file = "watch_plan.json"

type t = {
  runs_dir : string;
  run : Run_record.run;
  report : Trade_report.t;
  log : string -> unit;
}

let dir t = t.run.record.dir
let report t = t.report
let log t = t.log

(* Both consoles' sessions log at once. *)
let locked_log lock base record line =
  Mutex.protect lock (fun () ->
      base line;
      Run_record.append record story_file (line ^ "\n"))

let start ~runs_dir ~log:base info steps =
  Run_record.start ~runs_dir info ~checkpoint ~mode
  |> Result.map (fun (run : Run_record.run) ->
         let log = locked_log (Mutex.create ()) base run.record in
         log ("[Run] folder " ^ run.record.dir);
         let report = Trade_report.make ~log ~slots:Link_trade.roles steps in
         { runs_dir; run; report; log })

(* The folder's plan is the failed console's, else the left's: the hub shows
   a finished run from it, and the gate counts its steps. *)
let keep_plan t =
  let slot =
    Option.fold ~none:Link_trade.left_slot ~some:fst
      (Trade_report.failure t.report)
  in
  let src =
    List.fold_left Filename.concat (dir t) [ "slots"; slot; plan_file ]
  in
  if Sys.file_exists src then
    Run_record.copy_file ~src ~dst:(Run_record.path t.run.record plan_file)

let ending t : (unit, string) result -> Run_record.ending = function
  | Ok () -> { result = "pass"; at = ""; reason = "" }
  | Error reason ->
      let at =
        Option.fold ~none:"run" ~some:snd (Trade_report.failure t.report)
      in
      { result = "fail"; at; reason }

let summary_line (e : Run_record.ending) =
  if e.result = "pass" then "PASS"
  else Printf.sprintf "FAIL at %s: %s" e.at e.reason

let finish t result =
  let ending = ending t result in
  let summary = summary_line ending in
  keep_plan t;
  t.log (Printf.sprintf "[Run] %s: %s" (dir t) summary);
  Run_record.finish ~runs_dir:t.runs_dir t.run ~summary ending;
  result
