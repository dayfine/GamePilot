(* What an old run folder says of its run without a run.json, for
   gamepilot runs --backfill; the hub's own fallbacks are the same
   (daemon/src/run_history.cpp's read_run), and both are checked against the
   golden folders of protocol/run_folders. *)

module File_io = Repo_io.File_io
module Json_file = Repo_io.Json_file

let read_text path =
  Result.to_option
    (File_io.result (fun () ->
         In_channel.with_open_bin path In_channel.input_all))

let ms_per_s = 1000.

let mtime_ms path =
  match File_io.result (fun () -> Unix.stat path) with
  | Ok st -> Some (int_of_float (st.st_mtime *. ms_per_s))
  | Error _ -> None

let json_field path key =
  match Option.map Json_file.of_string (read_text path) with
  | Some (Ok (`Assoc fields)) -> List.assoc_opt key fields
  | _ -> None

let number = function
  | Some (`Int n) -> Some (float_of_int n)
  | Some (`Float f) -> Some f
  | _ -> None

(* The number after the last ["t_ms":] in [text], as the hub reads it
   (run_history.cpp: rfind, then from_chars): a cut last line falls back to
   the line before it. *)
let t_ms_key = {|"t_ms":|}

let rec last_key ?found text ~from =
  match Strings.Find.substring ~from text t_ms_key with
  | Some at -> last_key ~found:at text ~from:(at + 1)
  | None -> found

let number_char c =
  (c >= '0' && c <= '9') || c = '.' || c = '-' || c = '+' || c = 'e' || c = 'E'

let rec number_end text i =
  if i < String.length text && number_char text.[i] then number_end text (i + 1)
  else i

let number_at text at =
  let from = at + String.length t_ms_key in
  float_of_string_opt (String.sub text from (number_end text from - from))

let last_t_ms text = Option.bind (last_key text ~from:0) (number_at text)

(* The wire log's end from its last 64 KiB, so a long log costs little; its
   start from its first line within the first 512 bytes, as the hub reads
   them. *)
let tail_bytes = 65536
let head_bytes = 512

let tail ic =
  let size = in_channel_length ic in
  seek_in ic (max 0 (size - tail_bytes));
  really_input_string ic (size - pos_in ic)

let head ic = really_input_string ic (min head_bytes (in_channel_length ic))

let read_wire path read =
  Result.to_option
    (File_io.result (fun () -> In_channel.with_open_bin path read))

let first_line text =
  match String.index_opt text '\n' with
  | Some n -> String.sub text 0 n
  | None -> text

(* The hub's: no end unless the last t_ms is past 0; a start of 0 when the
   first line has none. *)
let wire_span path =
  match Option.bind (read_wire path tail) last_t_ms with
  | Some last when last > 0. ->
      let first =
        Option.bind (read_wire path head) (fun h -> last_t_ms (first_line h))
      in
      Some (Option.value first ~default:0., last)
  | _ -> None

let backend_of_output text =
  if Strings.Contains.substring text "daemon: mgba" then "mgba"
  else if
    String.starts_with ~prefix:"board:" text
    || Strings.Contains.substring text "daemon: switch"
    || Strings.Contains.substring text "daemon: board"
  then "switch"
  else ""

let output_backend dir =
  match read_text (Filename.concat dir "daemon.out") with
  | Some text ->
      backend_of_output
        (String.sub text 0 (min head_bytes (String.length text)))
  | None -> ""

let backend dir =
  match json_field (Filename.concat dir "daemon.json") "backend" with
  | Some (`String b) when b <> "" -> b
  | _ -> output_backend dir

(* Start and end, Unix ms: daemon.json's clock zero (when past 0) and the
   wire log's last line; else the wire log's span back from its last write;
   else the folder's mtime and no end. *)
let times dir =
  let wire = Filename.concat dir "wire.jsonl" in
  let zero =
    Option.map int_of_float
      (number
         (json_field (Filename.concat dir "daemon.json") "clock_zero_unix_ms"))
  in
  match (zero, wire_span wire, mtime_ms wire) with
  | Some z, Some (_, last), _ when z > 0 -> (z, Some (z + int_of_float last))
  | Some z, None, _ when z > 0 -> (z, None)
  | _, Some (first, last), Some written when written > 0 ->
      (written - int_of_float (last -. first), Some written)
  | _ -> (Option.value (mtime_ms dir) ~default:0, None)

let of_folder dir =
  let started, ended = times dir in
  [ ("backend", `String (backend dir)); ("started_ms", `Int started) ]
  @ Option.fold ~none:[] ~some:(fun e -> [ ("ended_ms", `Int e) ]) ended

let preflight_verdict checkpoint lines =
  let prefix = "[Preflight] " ^ checkpoint ^ ": " in
  let verdict =
    List.find_map
      (fun line ->
        if String.starts_with ~prefix line then
          let n = String.length prefix in
          Some (String.sub line n (String.length line - n))
        else None)
      (List.rev lines)
  in
  let s v = `String v in
  match verdict with
  | None -> []
  | Some "the save holds what it needs" -> [ ("result", s "pass") ]
  | Some why ->
      [ ("result", s "fail"); ("at", s "preflight"); ("reason", s why) ]
