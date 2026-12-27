type ttl = { heavy_s : float; folder_s : float }

let day_s = 86_400.
let heavy_days = 2.
let folder_days = 30.

let default_ttl =
  { heavy_s = heavy_days *. day_s; folder_s = folder_days *. day_s }

let idle_days = 1.
let idle_s = idle_days *. day_s

let end_of_idle ~now_s ~last_write_s =
  if now_s -. last_write_s >= idle_s then Some last_write_s else None

let heavy_names = [ "frames"; "wire.jsonl"; "wire.jsonl.gz" ]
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
