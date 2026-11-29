module R = Claim_record

let ( let* ) = Result.bind
let io = Repo_io.File_io.result
let ms_per_s = 1000.
let now_ms () = int_of_float (Unix.gettimeofday () *. ms_per_s)
let tm_year_base = 1900

type off = { by : string; at_ms : int; note : string }

type reservation = {
  for_owner : string;
  by : string;
  at_ms : int;
  note : string;
}

let file ~root key name = Filename.concat (Filename.concat root key) name
let off_file ~root key = file ~root key "off.json"
let reserve_file ~root key = file ~root key "reserve.json"

let text fields key =
  match List.assoc_opt key fields with
  | Some (`String s) -> Ok s
  | _ -> Error (key ^ ": expected a string")

let int fields key =
  match List.assoc_opt key fields with
  | Some (`Int i) -> Ok i
  | _ -> Error (key ^ ": expected an integer")

(* The file's fields, or [None] when it does not exist. *)
let read_fields path =
  if not (Sys.file_exists path) then Ok None
  else
    match Repo_io.Json_file.read path with
    | Ok (`Assoc fields) -> Ok (Some fields)
    | Ok _ -> Error (path ^ ": expected an object")
    | Error e -> Error e

let off_of_fields f =
  let* by = text f "by" in
  let* at_ms = int f "at_ms" in
  let* note = text f "note" in
  Ok { by; at_ms; note }

let reservation_of_fields f =
  let* for_owner = text f "for" in
  let* by = text f "by" in
  let* at_ms = int f "at_ms" in
  let* note = text f "note" in
  Ok { for_owner; by; at_ms; note }

let read path decode =
  let* fields = read_fields path in
  match fields with
  | None -> Ok None
  | Some f -> Result.map Option.some (decode f)

let off ~root key = read (off_file ~root key) off_of_fields
let reservation ~root key = read (reserve_file ~root key) reservation_of_fields

(* The file written, then the event in the history (which makes the folder). *)
let write ~root key path json event =
  let* () = Claim.record ~root key event in
  Repo_io.Json_file.write path json

let remove path = io (fun () -> Sys.remove path)

let turn_off ~root key ~owner ~note =
  write ~root key (off_file ~root key)
    (`Assoc
       [
         ("by", `String owner);
         ("at_ms", `Int (now_ms ()));
         ("note", `String note);
       ])
    (R.Turned_off { owner; note })

let turn_on ~root key ~owner =
  let path = off_file ~root key in
  if not (Sys.file_exists path) then Error ("console " ^ key ^ " is not off")
  else
    let* () = remove path in
    Claim.record ~root key (R.Turned_on { owner })

let reserve ~root key ~for_owner ~owner ~note =
  write ~root key (reserve_file ~root key)
    (`Assoc
       [
         ("for", `String for_owner);
         ("by", `String owner);
         ("at_ms", `Int (now_ms ()));
         ("note", `String note);
       ])
    (R.Reserved { for_owner; owner; note })

let end_reservation ~root key ~owner =
  let path = reserve_file ~root key in
  if not (Sys.file_exists path) then
    Error ("console " ^ key ^ " has no reservation")
  else
    let* () = remove path in
    Claim.record ~root key (R.Reservation_ended { owner })

let date_time ms =
  let t = Unix.localtime (float_of_int ms /. ms_per_s) in
  Printf.sprintf "%04d-%02d-%02d %02d:%02d" (t.tm_year + tm_year_base)
    (t.tm_mon + 1) t.tm_mday t.tm_hour t.tm_min

let refuse_reserved key (r : reservation) =
  Error
    (Printf.sprintf
       "console %s is reserved for %s (by %s, at %s): %s; --override to use it \
        anyway"
       key r.for_owner r.by (date_time r.at_ms) r.note)

let admit_reserved ~root key ~owner ~override (r : reservation) =
  if r.for_owner = owner then Ok ()
  else if override then
    Claim.record ~root key (R.Overridden { owner; for_owner = r.for_owner })
  else refuse_reserved key r

let admit ~root key ~owner ~override =
  let* off = off ~root key in
  match off with
  | Some o ->
      Error
        (Printf.sprintf "console %s is off (by %s, at %s): %s" key o.by
           (date_time o.at_ms) o.note)
  | None -> (
      let* r = reservation ~root key in
      match r with
      | None -> Ok ()
      | Some r -> admit_reserved ~root key ~owner ~override r)

let override_env = "GAMEPILOT_OVERRIDE"

let override_requested ?(getenv = Sys.getenv_opt) () =
  getenv override_env = Some "1"
