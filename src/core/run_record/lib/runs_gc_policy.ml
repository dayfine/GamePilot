type ttl = { pack_s : float; heavy_s : float; folder_s : float; kept_s : float }

let hour_s = 3_600.
let day_s = 86_400.
let pack_hours = 1.
let heavy_days = 2.
let folder_days = 14.
let kept_days = 30.

let default_ttl =
  {
    pack_s = pack_hours *. hour_s;
    heavy_s = heavy_days *. day_s;
    folder_s = folder_days *. day_s;
    kept_s = kept_days *. day_s;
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

let pinned_names entries =
  List.sort compare
    (List.filter (fun n -> worth_keeping n || List.mem n record_names) entries)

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

let evict_min_age_hours = 6.
let evict_min_age_s = evict_min_age_hours *. hour_s

type sized = { folder : folder; passed : bool; heavy_bytes : int; bytes : int }

module Names = Map.Make (String)

let drops steps =
  List.fold_left
    (fun drops (step : step) -> Names.add step.folder step.drop drops)
    Names.empty steps

let freed steps sized =
  let drops = drops steps in
  List.fold_left
    (fun sum s ->
      match Names.find_opt s.folder.name drops with
      | Some Whole -> sum + s.bytes
      | Some (Heavy _) -> sum + s.heavy_bytes
      | None -> sum)
    0 sized

(* What goes first when the folder is over its budget; within one, the run
   that ended longest ago. *)
type tier = Passed_bulk | Other_bulk | Folder

type candidate = {
  tier : tier;
  ended_s : float;
  run : folder;
  drop : drop;
  frees : int;
}

let heavy_of folder =
  List.filter (fun n -> List.mem n folder.entries) heavy_names

(* A whole folder comes after every bulk, so its bulk is gone by then. *)
let bulk_and_whole ~ended_s ~planned (s : sized) =
  let candidate tier drop frees =
    { tier; ended_s; run = s.folder; drop; frees }
  in
  let whole = candidate Folder Whole (s.bytes - s.heavy_bytes) in
  let tier = if s.passed then Passed_bulk else Other_bulk in
  match (planned, heavy_of s.folder) with
  | Some _, _ | None, [] -> [ whole ]
  | None, heavy -> [ candidate tier (Heavy heavy) s.heavy_bytes; whole ]

let candidates ~now_s ~planned (s : sized) =
  match (s.folder.ended_s, Names.find_opt s.folder.name planned) with
  | None, _ | _, Some Whole -> []
  | Some ended_s, _ when now_s -. ended_s < evict_min_age_s -> []
  | Some ended_s, planned -> bulk_and_whole ~ended_s ~planned s

let rec take ~excess = function
  | c :: rest when excess > 0 -> c :: take ~excess:(excess - c.frees) rest
  | _ -> []

let evict ~now_s ~excess ~planned sized =
  let planned = drops planned in
  let taken =
    List.concat_map (candidates ~now_s ~planned) sized
    |> List.sort (fun a b -> compare (a.tier, a.ended_s) (b.tier, b.ended_s))
    |> take ~excess
  in
  let whole =
    List.fold_left
      (fun whole c ->
        if c.drop = Whole then Names.add c.run.name () whole else whole)
      Names.empty taken
  in
  List.filter_map
    (fun c ->
      if c.drop <> Whole && Names.mem c.run.name whole then None
      else Some { folder = c.run.name; save = unsaved c.run; drop = c.drop })
    taken

let pin_name = "PIN"

type kept = {
  of_run : string;
  ended : float option;
  holds : string list;
  run_there : bool;
}

(* A frame a program kept or proved something with, or a person's pin. *)
let pinned kept =
  List.mem pin_name kept.holds || List.exists is_kept_frame kept.holds

(* A folder someone made there by hand has neither: it is not a run's to
   remove. *)
let holds_failure kept =
  List.exists (fun name -> List.mem name failure_names) kept.holds

let expired ttl ~now_s kept =
  match kept.ended with
  | Some ended -> now_s -. ended >= ttl.kept_s
  | None -> false

let kept_plan ttl ~now_s kept =
  List.filter_map
    (fun k ->
      if
        holds_failure k && (not k.run_there)
        && (not (pinned k))
        && expired ttl ~now_s k
      then Some k.of_run
      else None)
    kept
