let run_id_env = "GAMEPILOT_RUN_ID"

(* Unix.tm counts years from 1900. *)
let tm_year_base = 1900

let stamped label =
  let t = Unix.localtime (Unix.gettimeofday ()) in
  Printf.sprintf "%s-%04d%02d%02d-%02d%02d%02d" label (t.tm_year + tm_year_base)
    (t.tm_mon + 1) t.tm_mday t.tm_hour t.tm_min t.tm_sec

let io = Repo_io.File_io.result
let ( let* ) = Result.bind
let log_perm = 0o644

(* The exit code of a detached child whose exec failed. *)
let exec_failed = 127

(* A PowerShell single-quoted string: a quote is doubled. *)
let quote s = "'" ^ String.concat "''" (String.split_on_char '\'' s) ^ "'"

(* Start-Process's -ArgumentList joins its items with spaces into one Windows
   command line, so each item carries its own double quotes. *)
let windows_arg a = quote ("\"" ^ a ^ "\"")

let powershell_args ~exe ~args ~log =
  let list = String.concat "," (List.map windows_arg args) in
  [
    "-NoProfile";
    "-NonInteractive";
    "-Command";
    String.concat " "
      [
        "Start-Process";
        "-WindowStyle Hidden";
        "-FilePath " ^ quote exe;
        (if args = [] then "" else "-ArgumentList " ^ list);
        "-RedirectStandardOutput " ^ quote log;
        "-RedirectStandardError " ^ quote (log ^ ".err");
      ];
  ]

let spawn_windows ~exe ~args ~log =
  let argv = Array.of_list ("powershell" :: powershell_args ~exe ~args ~log) in
  let* pid =
    io (fun () ->
        Unix.create_process "powershell" argv Unix.stdin Unix.stdout Unix.stderr)
  in
  let* _, status = io (fun () -> Unix.waitpid [] pid) in
  if status = Unix.WEXITED 0 then Ok ()
  else Error "powershell Start-Process could not start the run"

(* stdin from /dev/null, stdout and stderr appended to [log]. *)
let redirect ~log =
  let null = Unix.openfile "/dev/null" [ Unix.O_RDONLY ] 0 in
  let out =
    Unix.openfile log [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND ] log_perm
  in
  Unix.dup2 null Unix.stdin;
  Unix.dup2 out Unix.stdout;
  Unix.dup2 out Unix.stderr

(* In the forked child: a session of its own, then the command. *)
let become ~exe ~args ~log =
  ignore (io Unix.setsid);
  ignore
    (io (fun () ->
         redirect ~log;
         Unix.execv exe (Array.of_list (exe :: args))));
  Unix._exit exec_failed

let spawn_posix ~exe ~args ~log =
  let* pid = io Unix.fork in
  if pid = 0 then become ~exe ~args ~log else Ok ()

let spawn ~exe ~args ~log =
  if Sys.win32 then spawn_windows ~exe ~args ~log
  else spawn_posix ~exe ~args ~log
