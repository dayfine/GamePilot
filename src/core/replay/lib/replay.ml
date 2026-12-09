exception Divergence of string

(* Each entry keeps its 1-based line number in the log file. *)
type log = (int * Wire.log_line) array

let json_of_string s =
  match Yojson.Safe.from_string s with
  | j -> Ok j
  | exception Yojson.Json_error e -> Error e

let log_line_of_string s = Result.bind (json_of_string s) Wire.log_line_of_json

let parse_line (n, s) =
  match log_line_of_string s with
  | Ok line -> Ok (n, line)
  | Error e -> Error (Printf.sprintf "wire log line %d: %s" n e)

(* The first bad line's error. *)
let rec parse_lines acc = function
  | [] -> Ok (List.rev acc)
  | line :: rest -> (
      match parse_line line with
      | Ok parsed -> parse_lines (parsed :: acc) rest
      | Error e -> Error e)

(* A client line the program could have sent: not the holder's keep-awake
   setting (v1.26) or viewport (v1.29), which may come on a connection of its
   own before the program's first message. *)
let program_message (l : Wire.log_line) =
  match l.msg with
  | Request { call = Keepawake_set _ | Viewport_set _; _ } -> false
  | _ -> l.dir = In

(* The program's connection: the one of the log's first client line the
   program could have sent. Other clients' lines (a [gamepilot ctl] reading
   the screen, the holder's keep-awake setting) are not the program's. *)
let program_lines (lines : (int * Wire.log_line) list) =
  match List.find_opt (fun (_, l) -> program_message l) lines with
  | None -> lines
  | Some (_, first) ->
      List.filter
        (fun (_, (l : Wire.log_line)) -> l.dir = Daemon || l.conn = first.conn)
        lines

let log_of_lines lines =
  List.mapi (fun i s -> (i + 1, String.trim s)) lines
  |> List.filter (fun (_, s) -> s <> "")
  |> parse_lines []
  |> Result.map (fun parsed -> Array.of_list (program_lines parsed))

let log_of_file path =
  Result.bind
    (Repo_io.File_io.result (fun () ->
         In_channel.with_open_bin path In_channel.input_all))
    (fun text -> log_of_lines (String.split_on_char '\n' text))

let diverge fmt = Printf.ksprintf (fun s -> raise (Divergence s)) fmt
let is_dir dir ((_, l) : int * Wire.log_line) = l.dir = dir

let find_from (log : log) i p =
  let rec go i =
    if i >= Array.length log then None
    else if p log.(i) then Some i
    else go (i + 1)
  in
  go i

type new_probes = Request_match.new_probes = Refused | Allowed of string list

let probe_ids = List.map (fun (p : Wire.probe_spec) -> p.id)

let subscribed_ids ((_, l) : int * Wire.log_line) =
  match l.msg with
  | Request { call = Subscribe probes; _ } when l.dir = Wire.In ->
      probe_ids probes
  | _ -> []

(* Where the replay is in the log. *)
type cursor = {
  log : log;
  mutable probes : Request_match.probes;
      (* The new probes allowed, the log's probe ids, the new ones subscribed. *)
  mutable next_in : int; (* The next client message the program must send. *)
  mutable next_out : int; (* The next log entry to scan for daemon output. *)
  mutable ran_out : bool;
      (* The program waited for daemon output but the recorded client spoke
          first: the live run's wait ended there. The first time, the clock
          jumps to infinity so a pending [await] times out; waiting again is a
          divergence. *)
  mutable timed_out : bool;
      (* A wait timed out at a recorded point: the program follows its own
          failure path and need not send the rest. *)
}

(* [expected] is the log's client message at line [n], [actual] the program's. *)
let check r n ~expected ~actual =
  let mismatch what =
    diverge "wire log line %d: %s differs: program sent %s, log has %s" n what
      (Request_match.describe actual)
      (Request_match.describe expected)
  in
  match (expected, actual) with
  | Wire.Request e, Wire.Request a ->
      if Wire.method_name e.call <> Wire.method_name a.call then
        mismatch "method";
      Option.iter mismatch
        (Request_match.differing_field r.probes ~expected:e ~actual:a)
  | _ -> mismatch "message"

let next_client_message r = find_from r.log r.next_in (is_dir Wire.In)

(* The program's watch notifications are not in the wire log (the daemon keeps
   them out), so the replay drops them too. *)
let rec send r actual =
  match actual with
  | Wire.Notification
      ( Wire.Watch_plan _ | Wire.Watch_log _ | Wire.Watch_run _
      | Wire.Watch_counters _ ) ->
      ()
  | _ -> send_logged r actual

and send_logged r actual =
  r.ran_out <- false;
  match next_client_message r with
  | None ->
      diverge "program sent %s after the log's last client message"
        (Request_match.describe actual)
  | Some i ->
      let n, expected = r.log.(i) in
      check r n ~expected:expected.msg ~actual;
      r.probes <- Request_match.after r.probes actual;
      r.next_in <- i + 1

(* The program waits for daemon output, but the recorded client sent the
   message at index [j] first. *)
let client_spoke_first r j =
  if r.ran_out then
    let n, l = r.log.(j) in
    diverge
      "wire log line %d: program waits for daemon output, but the recorded \
       client sent %s first"
      n
      (Request_match.describe l.msg)
  else (
    r.ran_out <- true;
    r.timed_out <- true;
    Session.Idle)

(* Delivers the daemon output at index [i], unless the client spoke first. *)
let deliver r i =
  match next_client_message r with
  | Some j when j < i -> client_spoke_first r j
  | _ ->
      r.next_out <- i + 1;
      Session.Message (snd r.log.(i)).msg

let recv r =
  match find_from r.log r.next_out (is_dir Wire.Out) with
  | None -> Session.Closed "end of wire log"
  | Some i -> deliver r i

let transport r : Session.transport =
  {
    send = send r;
    recv = (fun () -> recv r);
    wall_ms = (fun () -> if r.ran_out then infinity else 0.);
  }

(* A program that returned without a wait timing out at a recorded point must
   have sent every logged client message and subscribed every allowed probe. *)
let check_finished r =
  match (next_client_message r, Request_match.unused r.probes) with
  | _ when r.timed_out -> ()
  | Some i, _ ->
      let n, l = r.log.(i) in
      diverge "wire log line %d: program ended without sending %s" n
        (Request_match.describe l.msg)
  | None, (_ :: _ as unused) ->
      diverge "program never subscribed the allowed new probes [%s]"
        (String.concat ", " unused)
  | None, [] -> ()

let run_with_backend ?(new_probes = Refused) log f =
  let r =
    {
      log;
      probes =
        {
          allowed = new_probes;
          logged = Array.to_list log |> List.concat_map subscribed_ids;
          added = [];
        };
      next_in = 0;
      next_out = 0;
      ran_out = false;
      timed_out = false;
    }
  in
  let result = Session.run_with_backend (transport r) f in
  check_finished r;
  result

let run ?new_probes log f =
  run_with_backend ?new_probes log (fun (_ : Wire.backend) -> f ())

let check_with_backend ?new_probes log body =
  match run_with_backend ?new_probes log body with
  | result -> result
  | exception Divergence message -> Error ("replay diverged: " ^ message)
  | exception Effects.Disconnected message ->
      Error ("replay disconnected: " ^ message)
  | exception Effects.Stop_requested message ->
      Error ("replay stopped: " ^ message)
  | exception Effects.Rpc_error error ->
      Error ("replay RPC error: " ^ error.message)
