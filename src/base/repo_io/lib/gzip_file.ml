let ( let* ) = Result.bind
let tool = "gzip"
let suffix = ".gz"
let part_suffix = ".part"
let file_mode = 0o644

(* gzip, with nothing to read and its messages thrown away. *)
let spawn ~null ~out args =
  Unix.create_process tool (Array.of_list (tool :: args)) null out null

(* gzip's exit status; its output goes to [out] when given. *)
let status ?out args =
  File_io.result (fun () ->
      let null = Unix.openfile Filename.null [ Unix.O_RDWR ] 0 in
      let out = Option.value out ~default:null in
      let run () = snd (Unix.waitpid [] (spawn ~null ~out args)) in
      Fun.protect ~finally:(fun () -> Unix.close null) run)

let finished what = function
  | Unix.WEXITED 0 -> Ok ()
  | _ -> Error (tool ^ " could not " ^ what)

let available () =
  Result.is_ok (Result.bind (status [ "--version" ]) (finished "start"))

(* -1: a log is packed while a finishing run waits and is deleted two days
   later, so speed counts for more than the last of the size. -n: no name or
   time in the header, so the same bytes pack the same way. *)
let write_packed ~src ~dst =
  let flags = [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] in
  let* out = File_io.result (fun () -> Unix.openfile dst flags file_mode) in
  let status = status ~out [ "-1"; "-n"; "-c"; src ] in
  let* () = File_io.result (fun () -> Unix.close out) in
  Result.bind status (finished ("pack " ^ src))

let keep_times ~src ~dst =
  File_io.result (fun () ->
      let st = Unix.stat src in
      Unix.utimes dst st.st_atime st.st_mtime)

let remove path = File_io.result (fun () -> Sys.remove path)

(* The packed file is whole before it gets its name, and the plain one goes
   last: whatever stops this, no bytes are lost. *)
let pack path =
  let packed = path ^ suffix in
  let part = packed ^ part_suffix in
  if Sys.file_exists packed then Error (packed ^ " is already there")
  else
    let made =
      let* () = write_packed ~src:path ~dst:part in
      let* () = keep_times ~src:path ~dst:part in
      File_io.result (fun () -> Sys.rename part packed)
    in
    match made with
    | Ok () -> remove path
    | Error e ->
        let (_ : (unit, string) result) = remove part in
        Error e

let unpacked path =
  let* text, status =
    File_io.result (fun () ->
        let ic = Unix.open_process_args_in tool [| tool; "-dc"; path |] in
        In_channel.set_binary_mode ic true;
        let text = In_channel.input_all ic in
        (text, Unix.close_process_in ic))
  in
  Result.map (fun () -> text) (finished ("read " ^ path) status)

let contents path =
  let packed = path ^ suffix in
  if Filename.check_suffix path suffix then unpacked path
  else if (not (Sys.file_exists path)) && Sys.file_exists packed then
    unpacked packed
  else File_io.read path
