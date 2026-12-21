(* gamepilot runs wait RUN_DIR | --console ID [--timeout S]

   Blocks until a run ends and prints its result line: PASS or FAIL, the
   checkpoint, where and why it failed, and the run folder. A run folder ends
   when its run.json has a result; one with no result, no live daemon in the
   watch registry and no wire log written for a while died. A console's run
   (its claim, Console_claim) ends when it gives the console up; its last run
   folder is the one shown. Exit 0 on PASS, 1 otherwise. *)

module Claim = Console_claim.Claim
module R = Wire.Watch_registry

let ( let* ) = Result.bind
let usage = "  gamepilot runs wait RUN_DIR | --console ID [--timeout S]\n"
let poll_s = 2.
let quiet_s = 60.

type target = Folder of string | Console of string
type flags = { target : target option; timeout_s : float option }

let rec parse f = function
  | [] -> Ok f
  | "--console" :: id :: rest ->
      parse { f with target = Some (Console id) } rest
  | "--timeout" :: v :: rest -> (
      match float_of_string_opt v with
      | Some s when s > 0. -> parse { f with timeout_s = Some s } rest
      | _ -> Error ("bad --timeout " ^ v))
  | dir :: rest when f.target = None && not (String.starts_with ~prefix:"-" dir)
    ->
      parse { f with target = Some (Folder dir) } rest
  | a :: _ -> Error ("unknown argument " ^ a)

let outcome dir =
  match Repo_io.Json_file.read (Filename.concat dir "run.json") with
  | Ok json -> Run_record.outcome_of_run_json json
  | Error _ -> None

let line dir (checkpoint, (e : Run_record.ending)) =
  let where =
    match (e.at, e.reason) with
    | "", "" -> ""
    | at, reason -> Printf.sprintf " at %s: %s" at reason
  in
  Printf.sprintf "%s %s%s %s"
    (String.uppercase_ascii e.result)
    checkpoint where dir

let finish dir o =
  print_endline (line dir o);
  Ok (if (snd o).Run_record.result = "pass" then 0 else 1)

let same_folder a b = Filename.basename a = Filename.basename b

(* A live daemon serves the folder, or its wire log was written lately. *)
let active dir =
  let watch = Filename.concat (Filename.dirname dir) ".watch" in
  let served =
    Runs_command.live_entries watch
    |> List.exists (fun (e : R.entry) -> same_folder e.run_folder dir)
  in
  let wire = Filename.concat dir "wire.jsonl" in
  let written () = Unix.gettimeofday () -. (Unix.stat wire).st_mtime in
  served
  || Result.fold
       ~ok:(fun s -> s < quiet_s)
       ~error:(fun _ -> false)
       (Repo_io.File_io.result written)

let timed_out deadline =
  Option.fold ~none:false ~some:(fun d -> Unix.gettimeofday () > d) deadline

let rec wait_folder ~deadline dir =
  match outcome dir with
  | Some o -> finish dir o
  | None when not (active dir) ->
      Printf.printf "UNKNOWN (no result, no daemon) %s\n" dir;
      Ok 1
  | None when timed_out deadline -> Error ("timed out waiting for " ^ dir)
  | None ->
      Unix.sleepf poll_s;
      wait_folder ~deadline dir

(* The run holding the console, and the last run folder its daemon had. *)
let rec wait_console ~root ~deadline id folder =
  match Claim.find_run ~root id with
  | None -> (
      match Option.map (fun d -> (d, outcome d)) folder with
      | Some (d, Some o) -> finish d o
      | Some (d, None) -> wait_folder ~deadline d
      | None -> Error ("run " ^ id ^ " ended before it had a run folder"))
  | Some _ when timed_out deadline -> Error ("timed out waiting for run " ^ id)
  | Some v ->
      let dir =
        Option.map
          (fun (d : Console_claim.Claim_record.daemon) -> d.log_dir)
          v.holder.daemon
      in
      Unix.sleepf poll_s;
      wait_console ~root ~deadline id (if dir = None then folder else dir)

let console ~deadline id =
  let root = Claim.default_root () in
  let* key = Console_cli.console_key id in
  match Claim.read ~root key with
  | Claim.Held { holder = { kind = Run; id = run; _ }; _ } ->
      wait_console ~root ~deadline run None
  | Claim.Held _ -> Error ("console " ^ id ^ " is held by a session, not a run")
  | Claim.Held_unread e -> Error ("console " ^ id ^ "'s claim: " ^ e)
  | Claim.Free -> Error ("no run holds console " ^ id)

let main args =
  let* f = parse { target = None; timeout_s = None } args in
  let deadline = Option.map (( +. ) (Unix.gettimeofday ())) f.timeout_s in
  match f.target with
  | None -> Error "runs wait needs a run folder or --console ID"
  | Some (Folder dir) -> wait_folder ~deadline dir
  | Some (Console id) -> console ~deadline id
