type t = { pid : int; command : string; name : string }

(* lsof -F pcn: a process set (p, then c) followed by its files (n). *)
let parse_line (pid, command, acc) line =
  let n = String.length line in
  if n < 1 then (pid, command, acc)
  else
    let v = String.sub line 1 (n - 1) in
    match line.[0] with
    | 'p' -> (int_of_string_opt v, "", acc)
    | 'c' -> (pid, v, acc)
    | 'n' -> (
        match pid with
        | Some pid -> (Some pid, command, { pid; command; name = v } :: acc)
        | None -> (pid, command, acc))
    | _ -> (pid, command, acc)

let parse lines =
  let _, _, acc = List.fold_left parse_line (None, "", []) lines in
  List.rev acc

(* lsof exits 1 when none of the files is open: its output is still read. *)
let run_lsof args =
  let argv = Array.of_list ([ "lsof"; "-F"; "pcn"; "+c"; "0" ] @ args) in
  Repo_io.File_io.result (fun () ->
      let ic = Unix.open_process_args_in "lsof" argv in
      let lines = In_channel.input_lines ic in
      ignore (Unix.close_process_in ic);
      lines)

let list args =
  if Sys.win32 then []
  else match run_lsof args with Ok lines -> parse lines | Error _ -> []

let on_port port =
  List.nth_opt (list [ "-nP"; "-iTCP:" ^ string_of_int port; "-sTCP:LISTEN" ]) 0

(* Its working folder is one file every process has open. *)
let command_of pid =
  Option.map
    (fun o -> o.command)
    (List.nth_opt (list [ "-p"; string_of_int pid; "-a"; "-d"; "cwd" ]) 0)
