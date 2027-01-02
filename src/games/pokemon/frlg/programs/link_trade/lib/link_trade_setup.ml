let ( let* ) = Result.bind

type t = {
  daemon : string;
  runs_dir : string;
  console_ids : string list;
  options : (string * string) list;
  slot_options : (string * (string * string) list) list;
  program : (string * string) list;
  keep_session : bool;
  log : string -> unit;
}

type asked = {
  plan : Trade_plan.t option;
  starts : (string * Grid_geometry.Direction.t) list;
}

let make ?(slot_options = []) ?(program = []) ?(keep_session = false)
    ?(log = ignore) ~daemon ~runs_dir ~console_ids ~options () =
  {
    daemon;
    runs_dir;
    console_ids;
    options;
    slot_options;
    program;
    keep_session;
    log;
  }

let decls = Frlg_actions.Link_trade_options.decls
let option t key = List.assoc_opt key t.options
let saves_at_desk t = option t "save_at_desk" = Some "true"
let checked options = Result.map ignore (Run_options.check decls options)

let rec each f = function
  | [] -> Ok ()
  | x :: rest ->
      let* () = f x in
      each f rest

let slot_keys =
  Link_trade.roles @ List.mapi (fun i _ -> string_of_int i) Link_trade.roles

(* Only the town differs by console: another key would be ignored. *)
let check_slot (slot, options) =
  let* () =
    if List.mem slot slot_keys then Ok ()
    else
      Error
        (Printf.sprintf "--slot-options %s: no such slot (%s)" slot
           (String.concat ", " slot_keys))
  in
  let* () = checked options in
  match List.find_opt (fun (key, _) -> key <> "town") options with
  | None -> Ok ()
  | Some (key, _) ->
      Error
        (Printf.sprintf "--slot-options %s:%s: only town is per console" slot
           key)

let first_some options = List.find_map Fun.id options

(* The slot's town: by name, then by index, then every console's. *)
let town t i role =
  let own key =
    Option.bind (List.assoc_opt key t.slot_options) (List.assoc_opt "town")
  in
  let missing =
    Printf.sprintf
      "start=door needs a town for %s (--slot-options %s:town=TOWN)" role role
  in
  first_some [ own role; own (string_of_int i); option t "town" ]
  |> Option.to_result ~none:missing

let outside_place town = Printf.sprintf "%s_center_outside" town

let start_of t places i role =
  let* town = town t i role in
  let* place = Frlg_places.Place_table.find places (outside_place town) in
  Ok (role, place.facing)

(* In role order, so the first console at fault is the one named. *)
let rec starts_from t places i = function
  | [] -> Ok []
  | role :: roles ->
      let* start = start_of t places i role in
      let* rest = starts_from t places (i + 1) roles in
      Ok (start :: rest)

let starts t =
  if option t "start" = Some "desk" then Ok []
  else
    let* places = Frlg_places.Place_table.load () in
    starts_from t places 0 Link_trade.roles

let plan t =
  if option t "stop_at" = Some "desk" then Ok None
  else Result.map Option.some (Trade_plan.of_raw_options t.options)

let check t =
  let* () = checked t.options in
  let* () = each check_slot t.slot_options in
  let* plan = plan t in
  let* starts = starts t in
  Ok { plan; starts }
