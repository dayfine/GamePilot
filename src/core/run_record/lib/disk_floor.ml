let bytes_per_kib = 1024L
let max_kib = Int64.div Int64.max_int bytes_per_kib
let bytes_per_gib = Runs_gc.bytes_per_gib
let warn_gib = 50.
let refuse_gib = 10.
let off_env = "GAMEPILOT_DISK_FLOOR"
let check_interval_s = 60.
let is_disabled ?(getenv = Sys.getenv_opt) () = getenv off_env = Some "off"
let is_space = function ' ' | '\t' | '\r' -> true | _ -> false

let split_words s =
  let len = String.length s in
  let rec skip i acc =
    if i >= len then List.rev acc
    else if is_space s.[i] then skip (i + 1) acc
    else take i (i + 1) acc
  and take start i acc =
    if i >= len || is_space s.[i] then
      skip i (String.sub s start (i - start) :: acc)
    else take start (i + 1) acc
  in
  skip 0 []

let is_digits s = s <> "" && String.for_all (fun c -> c >= '0' && c <= '9') s

let is_capacity tok =
  tok = "-"
  || String.ends_with ~suffix:"%" tok
     && is_digits (String.sub tok 0 (String.length tok - 1))

let parse_nonneg tok =
  match Int64.of_string_opt tok with
  | Some n when n >= Int64.zero -> Some n
  | _ -> None

(* Clamp negative available counts (e.g. ext4 reserved blocks) to zero. *)
let kib_to_bytes kib =
  let nonneg = Int64.max Int64.zero kib in
  if nonneg > max_kib then Error "df available blocks overflow"
  else Ok (Int64.mul nonneg bytes_per_kib)

(* Find the first (total, used, avail, capacity) run preceded by a filesystem
   token and followed by at least one mount-point token. *)
let rec find_avail_kib = function
  | total :: used :: avail :: cap :: _mount :: _
    when Option.is_some (parse_nonneg total)
         && Option.is_some (parse_nonneg used)
         && is_capacity cap -> (
      match Int64.of_string_opt avail with
      | Some kib -> kib_to_bytes kib
      | None -> Error "df available column is not an integer")
  | _ :: rest -> find_avail_kib rest
  | [] -> Error "df output missing expected columns"

let non_empty_lines text =
  String.split_on_char '\n' text
  |> List.map String.trim
  |> List.filter (fun l -> l <> "")

let parse_df_k_output text =
  match non_empty_lines text with
  | _header :: (_ :: _ as data_lines) -> (
      match List.concat_map split_words data_lines with
      | _fs :: rest -> find_avail_kib rest
      | [] -> Error "df output has no data row")
  | _ -> Error "df output has no data row"

let rec existing_ancestor path =
  let parent = Filename.dirname path in
  if Sys.file_exists path || parent = path then path
  else existing_ancestor parent

let read_df_channel ic =
  let closed = ref false in
  let close () =
    if not !closed then (
      closed := true;
      ignore (Unix.close_process_in ic))
  in
  let read () =
    let text = In_channel.input_all ic in
    closed := true;
    (text, Unix.close_process_in ic)
  in
  Fun.protect ~finally:close read

let run_df dir =
  Repo_io.File_io.result (fun () ->
      read_df_channel (Unix.open_process_args_in "df" [| "df"; "-kP"; dir |]))

let decode_df_result (text, status) =
  match status with
  | Unix.WEXITED 0 -> parse_df_k_output text
  | Unix.WEXITED code -> Error (Printf.sprintf "df exited with status %d" code)
  | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> Error "df terminated abnormally"

let free_bytes dir =
  if Sys.win32 then Error "free space check unsupported on Windows"
  else Result.bind (run_df (existing_ancestor dir)) decode_df_result

type status =
  | Ok of { free_gib : float }
  | Low of { free_gib : float; warn_gib : float }
  | Full of { free_gib : float; refuse_gib : float }
  | Unknown of string

let judge ?(warn_gib = warn_gib) ?(refuse_gib = refuse_gib) free_bytes =
  let free_gib = Int64.to_float free_bytes /. bytes_per_gib in
  if free_gib < refuse_gib then Full { free_gib; refuse_gib }
  else if free_gib < warn_gib then Low { free_gib; warn_gib }
  else Ok { free_gib }

let message = function
  | Ok { free_gib } -> Printf.sprintf "disk free: %.2f GiB" free_gib
  | Low { free_gib; warn_gib } ->
      Printf.sprintf
        "low disk space: %.2f GiB free (under %.0f GiB floor); run `gamepilot \
         runs gc --apply` to free space"
        free_gib warn_gib
  | Full { free_gib; refuse_gib } ->
      Printf.sprintf
        "refusing run: %.2f GiB free (under %.0f GiB floor); run `gamepilot \
         runs gc --apply` to free space"
        free_gib refuse_gib
  | Unknown reason -> Printf.sprintf "disk free space unknown (%s)" reason

let status_of ?(free_bytes = free_bytes) ?(warn_gib = warn_gib)
    ?(refuse_gib = refuse_gib) dir =
  match free_bytes dir with
  | Stdlib.Ok bytes -> judge ~warn_gib ~refuse_gib bytes
  | Stdlib.Error reason -> Unknown reason

let check ?free_bytes ?warn_gib ?refuse_gib ?getenv ~runs_dir ~log () =
  if is_disabled ?getenv () then Stdlib.Ok ()
  else
    match status_of ?free_bytes ?warn_gib ?refuse_gib runs_dir with
    | Ok _ -> Stdlib.Ok ()
    | (Low _ | Unknown _) as s ->
        log (message s);
        Stdlib.Ok ()
    | Full _ as s -> Stdlib.Error (message s)

type level = Level_ok | Level_low | Level_full

type monitor = {
  interval_s : float;
  disabled : bool;
  probe : unit -> status;
  mutable last_check_s : float option;
  mutable last_level : level option;
}

let create_monitor ?(interval_s = check_interval_s) ?free_bytes ?warn_gib
    ?refuse_gib ?getenv ~runs_dir () =
  let disabled = is_disabled ?getenv () in
  let probe () = status_of ?free_bytes ?warn_gib ?refuse_gib runs_dir in
  { interval_s; disabled; probe; last_check_s = None; last_level = None }

let is_due ~now_s m =
  match m.last_check_s with
  | None -> true
  | Some prev -> now_s -. prev >= m.interval_s

let transition m = function
  | Unknown _ -> None
  | Low _ as s ->
      let changed = m.last_level <> Some Level_low in
      m.last_level <- Some Level_low;
      if changed then Some (message s) else None
  | Full _ as s ->
      let changed = m.last_level <> Some Level_full in
      m.last_level <- Some Level_full;
      if changed then Some (message s) else None
  | Ok { free_gib } ->
      let recovered =
        m.last_level = Some Level_low || m.last_level = Some Level_full
      in
      m.last_level <- Some Level_ok;
      if recovered then
        Some (Printf.sprintf "disk space recovered: %.2f GiB free" free_gib)
      else None

let poll_monitor ~now_s m =
  if m.disabled || not (is_due ~now_s m) then None
  else (
    m.last_check_s <- Some now_s;
    transition m (m.probe ()))
