module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

let ( let* ) = Result.bind

type session = {
  console : string;
  port : int;
  watch_port : int option;
  args : string list;
}

type steps = {
  lease_free : port:int -> bool;
  stop : string -> (unit, string) result;
  start : session -> (unit, string) result;
}

let hub_session_prefix = "hub-manual-"

let idle steps (v : Claim.view) =
  match v.holder with
  | { kind = R.Session; id; daemon = Some d; args; _ }
    when (not (String.starts_with ~prefix:hub_session_prefix id))
         && steps.lease_free ~port:d.port ->
      Some { console = v.key; port = d.port; watch_port = d.watch_port; args }
  | _ -> None

(* The ports it had replace the ones in its flags: a session restarted many
   times keeps one pair. *)
let rec without_ports = function
  | ("--port" | "--watch-port") :: _ :: rest -> without_ports rest
  | a :: rest -> a :: without_ports rest
  | [] -> []

let restart_flags s =
  without_ports s.args
  @ [ "--port"; string_of_int s.port ]
  @ Option.fold ~none:[]
      ~some:(fun p -> [ "--watch-port"; string_of_int p ])
      s.watch_port

let say = Printf.printf "[Console] %s\n%!"

let give_back steps = function
  | None -> ()
  | Some s -> (
      match steps.start s with
      | Ok () -> say (s.console ^ ": its session starts again")
      | Error e -> say (s.console ^ ": its session did not start again: " ^ e))

let hand_over steps ?args ~root key ~kind ~id ~owner s =
  say (key ^ ": stopping its idle session for this run");
  let* () = steps.stop key in
  match Claim.take ?args ~root key ~kind ~id ~owner with
  | Ok held -> Ok (held, Some s)
  | Error e ->
      give_back steps (Some s);
      Error e

let take steps ?args ~root key ~kind ~id ~owner =
  match Claim.take ?args ~root key ~kind ~id ~owner with
  | Ok held -> Ok (held, None)
  | Error e -> (
      match (kind, Claim.read ~root key) with
      | R.Run, Claim.Held v -> (
          match idle steps v with
          | Some s -> hand_over steps ?args ~root key ~kind ~id ~owner s
          | None -> Error e)
      | _ -> Error e)

let status_timeout_s = 3.

let lease_of_reply reply =
  match Wire.message_of_string reply with
  | Ok (Response { outcome = Ok result; _ }) ->
      Result.map
        (fun (s : Wire.Daemon_status.t) -> s.lease)
        (Wire.Daemon_status.of_json result)
  | Ok _ -> Error "not a status reply"
  | Error e -> Error e

let lease_free ~port =
  let line =
    Wire.string_of_message (Request { id = 1; call = Status }) ^ "\n"
  in
  match
    Result.bind
      (Daemon_call.request ~port ~timeout_s:status_timeout_s line)
      lease_of_reply
  with
  | Ok None -> true
  | Ok (Some _) | Error _ -> false

let stop ~root key =
  let owner = Console_claim.Owner.current () in
  Result.map ignore
    (Console_stop.stop ~root key ~owner ~force:false ~log:print_endline)

(* As long as [console watch] waits for its session's daemon: a session that
   ends at once (a daemon it cannot start) shows as no daemon by then. *)
let restart_timeout_s = 15.

let start ~root s =
  let* _id, log =
    Session_start.detached ~exe:Sys.executable_name
      ~runs_dir:(Run_record.default_runs_dir ())
      ~console:s.console (restart_flags s)
  in
  match
    Session_start.wait_for_daemon ~root s.console ~timeout_s:restart_timeout_s
  with
  | Up _ -> Ok ()
  | Taken h -> Error ("run " ^ h.id ^ " took the console first")
  | Timed_out ->
      Error
        (Printf.sprintf "no daemon within %.0f s; its output: %s"
           restart_timeout_s log)

let console_steps ~root = { lease_free; stop = stop ~root; start = start ~root }
