type ttl = { pack_s : float; heavy_s : float; folder_s : float }

let hour_s = 3_600.
let day_s = 86_400.
let pack_hours = 1.
let heavy_days = 2.
let folder_days = 14.

let default_ttl =
  {
    pack_s = pack_hours *. hour_s;
    heavy_s = heavy_days *. day_s;
    folder_s = folder_days *. day_s;
  }

let idle_days = 1.
let idle_s = idle_days *. day_s

let end_of_idle ~now_s ~last_write_s =
  if now_s -. last_write_s >= idle_s then Some last_write_s else None

let wire_log = "wire.jsonl"
let packed_wire_log = wire_log ^ Repo_io.Gzip_file.suffix
let heavy_names = [ "frames"; wire_log; packed_wire_log ]
let record_names = [ "run.json"; "summary.txt"; "KEEP" ]
let failure_names = [ "failure.png"; "failure.ss" ]

let is_kept_frame name =
  (String.starts_with ~prefix:Effects.kept_frame_prefix name
  || String.starts_with ~prefix:"proof-" name)
  && Filename.check_suffix name ".png"

let worth_keeping name = is_kept_frame name || List.mem name failure_names
let written_once = worth_keeping

let kept_names entries =
  if List.exists worth_keeping entries then
    List.sort compare
      (List.filter
         (fun n -> worth_keeping n || List.mem n record_names)
         entries)
  else []

type folder = {
  name : string;
  ended_s : float option;
  entries : string list;
  saved : string list;
}

type drop = Heavy of string list | Whole
type step = { folder : string; save : string list; drop : drop }

let drop ttl ~now_s folder =
  match folder.ended_s with
  | None -> None
  | Some ended_s ->
      let age = now_s -. ended_s in
      let heavy =
        List.filter (fun n -> List.mem n folder.entries) heavy_names
      in
      if age >= ttl.folder_s then Some Whole
      else if age >= ttl.heavy_s && heavy <> [] then Some (Heavy heavy)
      else None

let unsaved folder =
  List.filter
    (fun n -> not (List.mem n folder.saved))
    (kept_names folder.entries)

let step ttl ~now_s folder =
  Option.map
    (fun drop -> { folder = folder.name; save = unsaved folder; drop })
    (drop ttl ~now_s folder)

let plan ttl ~now_s folders = List.filter_map (step ttl ~now_s) folders

(* Not a log that goes now with the bulk, nor one beside a packed log: that
   folder was used again, and its packed log is not to be written over. Nor
   the log of a folder with no run.json, which its record is still to be made
   from (Folder_facts). *)
let packs ttl ~now_s folder =
  match folder.ended_s with
  | None -> false
  | Some ended_s ->
      let age = now_s -. ended_s in
      age >= ttl.pack_s && age < ttl.heavy_s
      && List.mem "run.json" folder.entries
      && List.mem wire_log folder.entries
      && not (List.mem packed_wire_log folder.entries)

let pack ttl ~now_s folders =
  List.filter_map
    (fun folder -> if packs ttl ~now_s folder then Some folder.name else None)
    folders
