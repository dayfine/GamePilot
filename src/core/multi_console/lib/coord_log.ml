open Json_field

type event =
  | Barrier_arrive of { phase : string; slot : string; round : int }
  | Barrier_release of { phase : string; round : int; slots : string list }
  | Barrier_abort of { phase : string; round : int; reason : string }
  | Ivar_fill of { name : string; value : string option }
  | Mailbox_send of { name : string; seq : int; value : string option }
  | Mailbox_recv of { name : string; seq : int; slot : string }
  | Scope_cancel of {
      scope_id : string;
      target_slot : string option;
      at_seq : int option;
      reason : string;
    }

type entry = { t_ms : float; event : event }

type recorder = {
  mutex : Mutex.t;
  now_ms : unit -> float;
  start_ms : float;
  channel : out_channel option;
  mutable rev_entries : entry list;
  mutable closed : bool;
}

type replayer = { all : entry list; mutable cursor : entry list }

let ms_per_s = 1000.
let wall_ms () = Unix.gettimeofday () *. ms_per_s

let string_opt_field key = function
  | None -> []
  | Some s -> [ (key, `String s) ]

let int_opt_field key = function None -> [] | Some n -> [ (key, `Int n) ]

let barrier_fields kind phase round extra =
  [ ("kind", `String kind); ("phase", `String phase); ("round", `Int round) ]
  @ extra

let event_fields = function
  | Barrier_arrive { phase; slot; round } ->
      barrier_fields "barrier_arrive" phase round [ ("slot", `String slot) ]
  | Barrier_release { phase; round; slots } ->
      let slot_json = List.map (fun s -> `String s) slots in
      barrier_fields "barrier_release" phase round
        [ ("slots", `List slot_json) ]
  | Barrier_abort { phase; round; reason } ->
      barrier_fields "barrier_abort" phase round [ ("reason", `String reason) ]
  | Ivar_fill { name; value } ->
      [ ("kind", `String "ivar_fill"); ("name", `String name) ]
      @ string_opt_field "value" value
  | Mailbox_send { name; seq; value } ->
      [
        ("kind", `String "mailbox_send");
        ("name", `String name);
        ("seq", `Int seq);
      ]
      @ string_opt_field "value" value
  | Mailbox_recv { name; seq; slot } ->
      [
        ("kind", `String "mailbox_recv");
        ("name", `String name);
        ("seq", `Int seq);
        ("slot", `String slot);
      ]
  | Scope_cancel { scope_id; target_slot; at_seq; reason } ->
      [
        ("kind", `String "scope_cancel");
        ("scope_id", `String scope_id);
        ("reason", `String reason);
      ]
      @ string_opt_field "target_slot" target_slot
      @ int_opt_field "at_seq" at_seq

let entry_to_json { t_ms; event } =
  `Assoc (("t_ms", `Float t_ms) :: event_fields event)

let encode_line entry = Yojson.Safe.to_string (entry_to_json entry)

let float_field ~where key obj =
  let* v = field ~where key obj in
  match v with
  | `Float f -> Ok f
  | `Int n -> Ok (float_of_int n)
  | _ -> error "%s%s must be a number." where key

let int_opt ~where key obj =
  match find key obj with
  | None | Some `Null -> Ok None
  | Some (`Int n) -> Ok (Some n)
  | Some _ -> error "%s%s must be an integer." where key

let decode_barrier_event ~where kind obj =
  let* phase = string ~where "phase" obj in
  let* round = int ~where "round" obj in
  match kind with
  | "barrier_arrive" ->
      let+ slot = string ~where "slot" obj in
      Barrier_arrive { phase; slot; round }
  | "barrier_release" ->
      let* raw = field ~where "slots" obj in
      let+ slots = strings (where ^ "slots") raw in
      Barrier_release { phase; round; slots }
  | _ ->
      let+ reason = string ~where "reason" obj in
      Barrier_abort { phase; round; reason }

let decode_mailbox_event ~where kind obj =
  let* name = string ~where "name" obj in
  let* seq = int ~where "seq" obj in
  if kind = "mailbox_send" then
    let+ value = string_opt ~where "value" obj in
    Mailbox_send { name; seq; value }
  else
    let+ slot = string ~where "slot" obj in
    Mailbox_recv { name; seq; slot }

let decode_scope_cancel ~where obj =
  let* scope_id = string ~where "scope_id" obj in
  let* target_slot = string_opt ~where "target_slot" obj in
  let* at_seq = int_opt ~where "at_seq" obj in
  let+ reason = string ~where "reason" obj in
  Scope_cancel { scope_id; target_slot; at_seq; reason }

let decode_event ~where obj =
  let* kind = string ~where "kind" obj in
  match kind with
  | "barrier_arrive" | "barrier_release" | "barrier_abort" ->
      decode_barrier_event ~where kind obj
  | "ivar_fill" ->
      let* name = string ~where "name" obj in
      let+ value = string_opt ~where "value" obj in
      Ivar_fill { name; value }
  | "mailbox_send" | "mailbox_recv" -> decode_mailbox_event ~where kind obj
  | "scope_cancel" -> decode_scope_cancel ~where obj
  | other -> error "%skind %S is unknown." where other

let entry_of_json ~where json =
  let* obj = as_object where json in
  let* t_ms = float_field ~where "t_ms" obj in
  let+ event = decode_event ~where obj in
  { t_ms; event }

let decode_line ~where line =
  match Repo_io.Json_file.of_string line with
  | Error msg -> error "%s%s" where msg
  | Ok json -> entry_of_json ~where json

let decode_non_blank ~where line_no line =
  let trimmed = String.trim line in
  if trimmed = "" then Ok None
  else
    let loc = Printf.sprintf "%s:%d: " where line_no in
    let+ entry = decode_line ~where:loc trimmed in
    Some entry

let read_lines ?(where = "coord.jsonl") lines =
  let rec go line_no acc = function
    | [] -> Ok (List.rev acc)
    | line :: rest ->
        let* decoded = decode_non_blank ~where line_no line in
        let acc' = match decoded with None -> acc | Some e -> e :: acc in
        go (line_no + 1) acc' rest
  in
  go 1 [] lines

let input_all_lines ch =
  let rec loop acc =
    match In_channel.input_line ch with
    | None -> List.rev acc
    | Some line -> loop (line :: acc)
  in
  loop []

let read_all_lines path =
  let open_and_read () =
    let ch = open_in path in
    Fun.protect
      ~finally:(fun () -> close_in_noerr ch)
      (fun () -> input_all_lines ch)
  in
  Repo_io.File_io.result open_and_read

let read_file path =
  let* lines = read_all_lines path in
  read_lines ~where:(Filename.basename path) lines

let make_recorder ~now_ms channel =
  {
    mutex = Mutex.create ();
    now_ms;
    start_ms = now_ms ();
    channel;
    rev_entries = [];
    closed = false;
  }

let create_memory ?(now_ms = wall_ms) () = make_recorder ~now_ms None

let create_file ?(now_ms = wall_ms) path =
  Repo_io.File_io.result (fun () ->
      let ch = open_out path in
      make_recorder ~now_ms (Some ch))

let write_channel ch entry =
  ignore
    (Repo_io.File_io.result (fun () ->
         output_string ch (encode_line entry);
         output_char ch '\n';
         flush ch))

let record r event =
  Mutex.protect r.mutex (fun () ->
      let entry = { t_ms = r.now_ms () -. r.start_ms; event } in
      r.rev_entries <- entry :: r.rev_entries;
      if not r.closed then
        Option.iter (fun ch -> write_channel ch entry) r.channel)

let entries r = Mutex.protect r.mutex (fun () -> List.rev r.rev_entries)

let close_locked r () =
  if r.closed then Ok ()
  else (
    r.closed <- true;
    match r.channel with
    | None -> Ok ()
    | Some ch -> Repo_io.File_io.result (fun () -> close_out ch))

let close r = Mutex.protect r.mutex (close_locked r)
let create_replayer all = { all; cursor = all }

let next_entry rp =
  match rp.cursor with
  | [] -> None
  | hd :: tl ->
      rp.cursor <- tl;
      Some hd

let cancel_at_seq rp ~scope_id ~slot =
  List.find_map
    (fun { event; _ } ->
      match event with
      | Scope_cancel { scope_id = sid; target_slot = Some s; at_seq; _ }
        when sid = scope_id && s = slot ->
          at_seq
      | _ -> None)
    rp.all
