(* The scarce-run gate's verify question, asked of its script
   (Scarce_verify.mli). The script prints nothing when it allows; its output
   (stdout and stderr together) is read back so the caller can show it where
   its own caller sees it: a terminal, or an HTTP answer. *)

let ( let* ) = Result.bind

type answer = Allowed | Refused of string | Unasked of string

let script = "dev/lib/scarce-run.sh"
let run_id_env = "SCARCE_RUN_ID"
let gate_refused = 3
let read_buf_size = 4096
let close_quietly fd = ignore (Repo_io.File_io.result (fun () -> Unix.close fd))

let rec read_all fd buf acc =
  let n = Unix.read fd buf 0 (Bytes.length buf) in
  if n = 0 then Buffer.contents acc
  else (
    Buffer.add_subbytes acc buf 0 n;
    read_all fd buf acc)

(* [sh ARGV] with its output to a pipe whose read end only this process
   keeps. *)
let spawn ~env argv =
  let* r, w = Repo_io.File_io.result (fun () -> Unix.pipe ~cloexec:true ()) in
  let spawned =
    Repo_io.File_io.result (fun () ->
        Unix.create_process_env "sh" argv env Unix.stdin w w)
  in
  close_quietly w;
  match spawned with
  | Ok pid -> Ok (pid, r)
  | Error e ->
      close_quietly r;
      Error e

(* The script's output and how it ended. *)
let output_of ~env argv =
  let* pid, r = spawn ~env argv in
  let out =
    Repo_io.File_io.result (fun () ->
        read_all r (Bytes.create read_buf_size) (Buffer.create read_buf_size))
  in
  close_quietly r;
  let* _, status = Repo_io.File_io.result (fun () -> Unix.waitpid [] pid) in
  Result.map (fun out -> (out, status)) out

let status_text = function
  | Unix.WEXITED n -> "exit " ^ string_of_int n
  | WSIGNALED n -> "killed by signal " ^ string_of_int n
  | WSTOPPED n -> "stopped by signal " ^ string_of_int n

let with_output why out =
  match String.trim out with "" -> why | text -> why ^ ": " ^ text

let ask_script ~env path ~command resource =
  let argv =
    [| "sh"; path; "verify"; "--resource"; resource; "--command"; command |]
  in
  match output_of ~env argv with
  | Ok (_, Unix.WEXITED 0) -> Allowed
  | Ok (out, WEXITED n) when n = gate_refused -> Refused (String.trim out)
  | Ok (out, status) ->
      Unasked (with_output (script ^ " verify: " ^ status_text status) out)
  | Error e -> Unasked e

let ask ?env ~command resource =
  let env = Option.value env ~default:(Unix.environment ()) in
  match Repo_io.Repo_files.locate script with
  | None -> Unasked ("no " ^ script ^ " in this folder or above it")
  | Some path -> ask_script ~env path ~command resource
