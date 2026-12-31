(* Manual_control, Manual_access and the hub's manual routes. The consoles are
   a fake: [fake_console_steps] keeps each console's claim and hand run slot in
   tables the test sets, records started sessions, slot lifecycle and taps, and
   has a clock the test moves; no process, socket or daemon is involved. *)

open OUnit2
open Matchers
open Ui_hub
module Claim = Console_claim.Claim
module R = Console_claim.Claim_record

type fake = {
  claims : (string, Claim.state) Hashtbl.t;
  slots : (string, unit) Hashtbl.t;
  mutable slot_refusal : string option;
  mutable slot_stop : string list;
  mutable slot_acquires : string list;
  mutable slot_releases : string list;
  mutable started : string list;
  mutable start_failure : string option;
  mutable taps : (int * string) list;  (** port, button *)
  mutable tilts : (int * string * int) list;  (** port, stick, hold_ms *)
  mutable released : int list;  (** the ports whose lease was given back *)
  mutable now : int;
  mutable refusal : string option;  (** what [admit] says, if it refuses *)
  mutable running : bool;  (** whether the session started last still runs *)
}

let new_fake () =
  {
    claims = Hashtbl.create 2;
    slots = Hashtbl.create 2;
    slot_refusal = None;
    slot_stop = [];
    slot_acquires = [];
    slot_releases = [];
    started = [];
    start_failure = None;
    taps = [];
    tilts = [];
    released = [];
    now = 1_000;
    refusal = None;
    running = true;
  }

let claim_of f console =
  Option.value (Hashtbl.find_opt f.claims console) ~default:Claim.Free

let tap_done = { Wire.batch_id = "tap"; seq = 1230; t_ms = 20599. }

let fake_console_steps f : Manual_control.console_steps =
  {
    read_claim = claim_of f;
    admit =
      (fun _ -> match f.refusal with Some why -> Error why | None -> Ok ());
    acquire_slot =
      (fun console ->
        match f.slot_refusal with
        | Some why -> Error why
        | None ->
            Hashtbl.replace f.slots console ();
            f.slot_acquires <- console :: f.slot_acquires;
            Ok ());
    release_slot =
      (fun console ->
        if Hashtbl.mem f.slots console then (
          Hashtbl.remove f.slots console;
          f.slot_releases <- console :: f.slot_releases));
    slot_stop_requested = (fun console -> List.mem console f.slot_stop);
    start_session =
      (fun console ->
        match f.start_failure with
        | Some why -> Error why
        | None ->
            f.started <- console :: f.started;
            Ok ("manual-" ^ console ^ "-1"));
    session_running = (fun _ -> f.running);
    start_error = (fun console -> console ^ ": daemon: cannot bind");
    tap =
      (fun ~port button ->
        f.taps <- (port, Wire.string_of_button button) :: f.taps;
        Ok tap_done);
    tilt =
      (fun ~port side _ ~hold_ms ->
        f.tilts <- (port, Daemon_tap.string_of_side side, hold_ms) :: f.tilts;
        Ok tap_done);
    release = (fun ~port -> f.released <- port :: f.released);
    now_ms = (fun () -> f.now);
  }

let holder ?(daemon_port = Some 5000) kind id : R.holder =
  {
    kind;
    id;
    owner = "tester";
    pid = 1;
    since_ms = 0;
    daemon =
      Option.map
        (fun port ->
          {
            R.pid = 2;
            port;
            watch_port = Some 47911;
            watch_token = None;
            log_dir = "/tmp";
            daemon_mtime = None;
          })
        daemon_port;
    args = [];
  }

let hold f console h =
  Hashtbl.replace f.claims console
    (Claim.Held { key = console; holder = h; stop_asked_by = None })

let session_up f console =
  hold f console (holder R.Session ("manual-" ^ console ^ "-1"))

let manual f = Manual_control.create Manual_access.Local (fake_console_steps f)
let press_a = {|{"button":"A"}|}
let code r = Result.map_error fst r
let int_printer = string_of_int
let strings = [%show: string list]

let member key = function
  | `Assoc fields -> List.assoc_opt key fields
  | _ -> None

let consoles_of json =
  match member "consoles" json with Some (`List l) -> l | _ -> []

let state_of m =
  match
    consoles_of (Manual_control.status_json (Some m) Manual_access.nobody)
  with
  | [ c ] -> (member "state" c, member "error" c)
  | _ -> (None, None)

let start_free_starts_session_and_takes_slot _ =
  let f = new_fake () in
  ignore (Manual_control.handle (manual f) "b" Start ~body:"");
  assert_that f.started (equal_to ~printer:strings [ "b" ]);
  assert_that (Hashtbl.mem f.slots "b") (equal_to true)

let start_free_reads_starting _ =
  let f = new_fake () in
  let r = Manual_control.handle (manual f) "b" Start ~body:"" in
  assert_that
    (Result.map (member "state") r)
    (is_ok_and_holds (is_some_and (equal_to (`String "starting"))))

let start_failure_releases_slot _ =
  let f = new_fake () in
  f.start_failure <- Some "board busy";
  assert_that
    (Manual_control.handle (manual f) "b" Start ~body:"")
    (is_error_and_holds (equal_to (409, "board busy")));
  assert_that (Hashtbl.mem f.slots "b") (equal_to false);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ])

let press_while_starting _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  assert_that
    (code (Manual_control.handle m "b" Press ~body:press_a))
    (is_error_and_holds (equal_to ~printer:int_printer 503))

let press_reaches_daemon _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  session_up f "b";
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  assert_that f.taps (elements_are [ equal_to (5000, "A") ])

let press_confirms_seq _ =
  let f = new_fake () in
  let m = manual f in
  session_up f "b";
  ignore (Manual_control.handle m "b" Start ~body:"");
  assert_that
    (Result.map (member "seq")
       (Manual_control.handle m "b" Press ~body:press_a))
    (is_ok_and_holds (is_some_and (equal_to (`Int 1230))))

let press_unknown_button _ =
  let f = new_fake () in
  let m = manual f in
  session_up f "b";
  ignore (Manual_control.handle m "b" Start ~body:"");
  assert_that
    (code (Manual_control.handle m "b" Press ~body:{|{"button":"Turbo"}|}))
    (is_error_and_holds (equal_to ~printer:int_printer 400))

let press_not_started _ =
  let f = new_fake () in
  hold f "b" (holder R.Session "manual-20261129");
  assert_that
    (code (Manual_control.handle (manual f) "b" Press ~body:press_a))
    (is_error_and_holds (equal_to ~printer:int_printer 409))

let start_refused_by_run _ =
  let f = new_fake () in
  hold f "b" (holder R.Run "supplies-1");
  assert_that
    (code (Manual_control.handle (manual f) "b" Start ~body:""))
    (is_error_and_holds (equal_to ~printer:int_printer 409))

let run_starts_no_session _ =
  let f = new_fake () in
  hold f "b" (holder R.Run "supplies-1");
  ignore (Manual_control.handle (manual f) "b" Start ~body:"");
  assert_that f.started is_empty;
  assert_that f.slot_acquires is_empty

let start_refused_by_busy_slot _ =
  let f = new_fake () in
  session_up f "b";
  f.slot_refusal <-
    Some "console b is held by run supplies-1 (alice): stop it to drive by hand";
  assert_that
    (Manual_control.handle (manual f) "b" Start ~body:"")
    (is_error_and_holds
       (equal_to
          ( 409,
            "console b is held by run supplies-1 (alice): stop it to drive by \
             hand" )));
  assert_that f.started is_empty

let start_refused_by_admit _ =
  let f = new_fake () in
  f.refusal <- Some "console b is off";
  assert_that
    (Manual_control.handle (manual f) "b" Start ~body:"")
    (is_error_and_holds (equal_to (409, "console b is off")));
  assert_that f.slot_acquires is_empty

let ints = [%show: int list]

(* Take Control of a persistent watch session: takes its hand slot, drives it
   in place, and leaving frees both its daemon lease and its hand slot while
   leaving the session running. *)
let leave_releases_lease_and_slot _ =
  let f = new_fake () in
  let m = manual f in
  hold f "b" (holder R.Session "manual-20261206-101500");
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  assert_that f.released is_empty;
  assert_that (Hashtbl.mem f.slots "b") (equal_to true);
  ignore (Manual_control.handle m "b" Leave ~body:"");
  assert_that (f.released, f.slot_releases) (equal_to ([ 5000 ], [ "b" ]));
  assert_that (Hashtbl.mem f.slots "b") (equal_to false);
  assert_that
    (consoles_of (Manual_control.status_json (Some m) Manual_access.nobody))
    is_empty

let leave_before_input_releases_slot_only _ =
  let f = new_fake () in
  let m = manual f in
  hold f "b" (holder R.Session "manual-20261206-101500");
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Leave ~body:"");
  assert_that f.released (equal_to ~printer:ints []);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ])

let idle_releases_lease_and_slot _ =
  let f = new_fake () in
  let m = manual f in
  hold f "b" (holder R.Session "manual-20261206-101500");
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  f.now <- f.now + Manual_control.default_timing.idle_ms + 1;
  Manual_control.sweep m;
  assert_that f.released (equal_to ~printer:ints [ 5000 ]);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ]);
  assert_that
    (consoles_of (Manual_control.status_json (Some m) Manual_access.nobody))
    is_empty

let gone_session_releases_lease_and_slot _ =
  let f = new_fake () in
  let m = manual f in
  hold f "b" (holder R.Session "manual-20261206-101500");
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  Hashtbl.remove f.claims "b";
  Manual_control.sweep m;
  assert_that f.released (equal_to ~printer:ints [ 5000 ]);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ]);
  assert_that
    (consoles_of (Manual_control.status_json (Some m) Manual_access.nobody))
    is_empty

let slot_stop_releases_on_sweep _ =
  let f = new_fake () in
  let m = manual f in
  session_up f "b";
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  f.slot_stop <- [ "b" ];
  Manual_control.sweep m;
  assert_that f.released (equal_to ~printer:ints [ 5000 ]);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ]);
  assert_that
    (consoles_of (Manual_control.status_json (Some m) Manual_access.nobody))
    is_empty

let slot_stop_refuses_press_and_releases _ =
  let f = new_fake () in
  let m = manual f in
  session_up f "b";
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  f.slot_stop <- [ "b" ];
  assert_that
    (code (Manual_control.handle m "b" Press ~body:press_a))
    (is_error_and_holds (equal_to ~printer:int_printer 409));
  assert_that f.released (equal_to ~printer:ints [ 5000 ]);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ])

let tap_after_leave_refused _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  session_up f "b";
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  ignore (Manual_control.handle m "b" Leave ~body:"");
  assert_that
    (code (Manual_control.handle m "b" Press ~body:press_a))
    (is_error_and_holds (equal_to ~printer:int_printer 409))

let start_after_leave_reuses_persistent_session _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  session_up f "b";
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  ignore (Manual_control.handle m "b" Leave ~body:"");
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  assert_that (List.length f.taps, f.started) (equal_to (2, [ "b" ]));
  assert_that (List.length f.slot_acquires) (equal_to ~printer:int_printer 2)

let tap_keeps_awake _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  session_up f "b";
  f.now <- f.now + Manual_control.default_timing.idle_ms;
  ignore (Manual_control.handle m "b" Press ~body:press_a);
  f.now <- f.now + 2;
  Manual_control.sweep m;
  assert_that (Hashtbl.mem f.slots "b") (equal_to true)

let leave_while_starting_releases_slot _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  ignore (Manual_control.handle m "b" Leave ~body:"");
  assert_that (Hashtbl.mem f.slots "b") (equal_to false);
  assert_that f.slot_releases (equal_to ~printer:strings [ "b" ]);
  assert_that
    (consoles_of (Manual_control.status_json (Some m) Manual_access.nobody))
    is_empty

let walk_up = {|{"stick":"left","x":0,"y":1,"hold_ms":100}|}

let driven f =
  let m = manual f in
  session_up f "b";
  ignore (Manual_control.handle m "b" Start ~body:"");
  m

let stick_reaches_daemon _ =
  let f = new_fake () in
  ignore (Manual_control.handle (driven f) "b" Stick ~body:walk_up);
  assert_that f.tilts (elements_are [ equal_to (5000, "left", 100) ])

let right_stick_reaches_daemon _ =
  let f = new_fake () in
  ignore
    (Manual_control.handle (driven f) "b" Stick
       ~body:{|{"stick":"right","x":-0.5,"y":0.25,"hold_ms":100}|});
  assert_that f.tilts (elements_are [ equal_to (5000, "right", 100) ])

let stick_confirms_seq _ =
  let f = new_fake () in
  assert_that
    (Result.map (member "seq")
       (Manual_control.handle (driven f) "b" Stick ~body:walk_up))
    (is_ok_and_holds (is_some_and (equal_to (`Int 1230))))

let bad_stick_is_400 body _ =
  let f = new_fake () in
  assert_that
    (code (Manual_control.handle (driven f) "b" Stick ~body))
    (is_error_and_holds (equal_to ~printer:int_printer 400))

let stick_not_started _ =
  let f = new_fake () in
  hold f "b" (holder R.Session "manual-20261129");
  assert_that
    (code (Manual_control.handle (manual f) "b" Stick ~body:walk_up))
    (is_error_and_holds (equal_to ~printer:int_printer 409))

let stick_keeps_awake _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  session_up f "b";
  f.now <- f.now + Manual_control.default_timing.idle_ms;
  ignore (Manual_control.handle m "b" Stick ~body:walk_up);
  f.now <- f.now + 2;
  Manual_control.sweep m;
  assert_that (Hashtbl.mem f.slots "b") (equal_to true)

let action_of_stick_path _ =
  assert_that
    (Manual_control.action_of_path "/api/consoles/b/manual/stick")
    (is_some_and (equal_to ("b", Manual_control.Stick)))

let watch_path_removed _ =
  assert_that
    (Manual_control.action_of_path "/api/consoles/b/manual/watch")
    is_none

(* A started session that ends before its daemon is up (the board busy, its
   port taken): started once more, then the console reads failed with why and
   frees its hand slot. *)
let ended_session_started_again _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  f.running <- false;
  assert_that (fst (state_of m)) (is_some_and (equal_to (`String "starting")));
  assert_that f.started (equal_to ~printer:strings [ "b"; "b" ])

let ended_twice_fails_and_frees_slot _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  f.running <- false;
  ignore (state_of m);
  assert_that (state_of m)
    (equal_to
       (Some (`String "failed"), Some (`String "b: daemon: cannot bind")));
  assert_that (Hashtbl.mem f.slots "b") (equal_to false);
  assert_that
    (Manual_control.handle m "b" Press ~body:press_a)
    (is_error_and_holds (equal_to (409, "b: daemon: cannot bind")))

let start_after_failure_starts_anew _ =
  let f = new_fake () in
  let m = manual f in
  ignore (Manual_control.handle m "b" Start ~body:"");
  f.running <- false;
  ignore (state_of m);
  ignore (state_of m);
  f.running <- true;
  ignore (Manual_control.handle m "b" Start ~body:"");
  assert_that (state_of m) (equal_to (Some (`String "starting"), Some `Null));
  assert_that (List.length f.started) (equal_to ~printer:int_printer 3);
  assert_that (Hashtbl.mem f.slots "b") (equal_to true)

let session_output =
  String.concat "\n"
    [
      "[Console] console-a: session manual-console-a-1";
      "the daemon exited: board: DTR = 1, RTS = 1";
      "board: [RSC]: CHECKSUM MISMATCH: Received bad data from device: bytes = \
       29";
      "daemon: switch, capture 0, 1920x1080 at 60.00 fps";
      "daemon: cannot bind 127.0.0.1:47900";
      "board: [RSC]: CHECKSUM MISMATCH: Received bad data from device: bytes = \
       12";
      "usage:";
      "daemon: not this one";
    ]

let start_error_names_daemon_line _ =
  assert_that
    (Manual_session.start_error_of_output session_output)
    (equal_to "daemon: cannot bind 127.0.0.1:47900")

let session_takes_any_port _ =
  let argv =
    Manual_session.session_argv ~console:"console-a" ~runs_dir:"/r"
      ~config_path:"/c.json" ~listen:None
  in
  assert_that argv
    (equal_to ~printer:strings
       [
         "console";
         "watch";
         "--console";
         "console-a";
         "--runs-dir";
         "/r";
         "--config";
         "/c.json";
         "--port";
         "0";
         "--foreground";
       ])

let action_of_press_path _ =
  assert_that
    (Manual_control.action_of_path "/api/consoles/b/manual/press")
    (is_some_and (equal_to ("b", Manual_control.Press)))

let local_caller = { Manual_access.local = true; control_header = true }

let access_off _ =
  assert_that
    (code (Manual_access.check None local_caller))
    (is_error_and_holds (equal_to ~printer:int_printer 403))

let access_needs_header _ =
  assert_that
    (code
       (Manual_access.check (Some Lan)
          { local_caller with control_header = false }))
    (is_error_and_holds (equal_to ~printer:int_printer 403))

let local_refuses_remote _ =
  assert_that
    (code
       (Manual_access.check (Some Local) { local_caller with local = false }))
    (is_error_and_holds (equal_to ~printer:int_printer 403))

let local_admits_local _ =
  assert_that (Manual_access.check (Some Local) local_caller) is_ok

let lan_admits_remote _ =
  assert_that
    (Manual_access.check (Some Lan) { local_caller with local = false })
    is_ok

let inet a = Unix.ADDR_INET (Unix.inet_addr_of_string a, 1)

let loopback_v4 _ =
  assert_that (Manual_access.is_loopback (inet "127.0.0.1")) (equal_to true)

let loopback_v6 _ =
  assert_that (Manual_access.is_loopback (inet "::1")) (equal_to true)

let lan_not_loopback _ =
  assert_that (Manual_access.is_loopback (inet "192.168.1.20")) (equal_to false)

let header_any_case _ =
  let raw = "POST /x HTTP/1.1\r\nx-gamepilot-control: 1\r\n\r\n{}" in
  assert_that
    (Ui_api.header raw Manual_access.control_header)
    (is_some_and (equal_to "1"))

let temp_hub () =
  let dir = Filename.temp_file "hub_manual_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  Run_manager.create
    ~config_path:(Filename.concat dir "consoles.json")
    ~runs_dir:dir ()

let route_off_forbidden _ =
  let c, _, _ =
    Http_router.route ~caller:local_caller (temp_hub ()) "POST"
      "/api/consoles/b/manual/start" ""
  in
  assert_that c (equal_to ~printer:int_printer 403)

let route_serves_panel _ =
  let c, _, _ = Http_router.route (temp_hub ()) "GET" "/manual.js" "" in
  assert_that c (equal_to ~printer:int_printer 200)

let route_status_off _ =
  let _, _, body = Http_router.route (temp_hub ()) "GET" "/api/manual" "" in
  assert_that
    (member "access" (Yojson.Safe.from_string body))
    (is_some_and (equal_to (`String "off")))

let same_host_allows_watch_port _ =
  assert_that
    (Manual_access.same_host_origin ~host:(Some "127.0.0.1:47902")
       ~origin:(Some "http://127.0.0.1:47901"))
    (equal_to (Some "http://127.0.0.1:47901"));
  assert_that
    (Manual_access.same_host_origin ~host:(Some "127.0.0.1:47902")
       ~origin:(Some "http://localhost:47911"))
    (equal_to (Some "http://localhost:47911"));
  assert_that
    (Manual_access.same_host_origin ~host:(Some "192.168.1.10:47902")
       ~origin:(Some "http://192.168.1.10:47901"))
    (equal_to (Some "http://192.168.1.10:47901"))

let same_host_rejects_other_site _ =
  assert_that
    (Manual_access.same_host_origin ~host:(Some "127.0.0.1:47902")
       ~origin:(Some "https://evil.example"))
    (equal_to None);
  assert_that
    (Manual_access.same_host_origin ~host:(Some "192.168.1.10:47902")
       ~origin:(Some "http://192.168.1.99:47901"))
    (equal_to None);
  assert_that (Manual_access.is_manual_path "/api/manual") (equal_to true);
  assert_that
    (Manual_access.is_manual_path "/api/consoles/b/manual/press")
    (equal_to true);
  assert_that (Manual_access.is_manual_path "/api/launch") (equal_to false)

let () =
  run_test_tt_main
    ("manual_control"
    >::: [
           "start on a free console starts a persistent session and takes slot"
           >:: start_free_starts_session_and_takes_slot;
           "a session starting reads starting" >:: start_free_reads_starting;
           "a session start failure releases the hand slot"
           >:: start_failure_releases_slot;
           "a tap while starting is 503" >:: press_while_starting;
           "a tap reaches the session's daemon" >:: press_reaches_daemon;
           "a tap confirms the daemon's seq" >:: press_confirms_seq;
           "an unknown button is 400" >:: press_unknown_button;
           "a tap before start is 409" >:: press_not_started;
           "a run's console is refused" >:: start_refused_by_run;
           "a run's console starts no session" >:: run_starts_no_session;
           "a busy run slot refuses Take Control" >:: start_refused_by_busy_slot;
           "Off or a reservation refuses" >:: start_refused_by_admit;
           "leaving releases lease and hand slot, keeping the session"
           >:: leave_releases_lease_and_slot;
           "leaving before any input releases hand slot only"
           >:: leave_before_input_releases_slot_only;
           "an idle console releases lease and hand slot"
           >:: idle_releases_lease_and_slot;
           "a gone session releases lease and hand slot"
           >:: gone_session_releases_lease_and_slot;
           "slot.stop releases lease and hand slot on sweep"
           >:: slot_stop_releases_on_sweep;
           "slot.stop refuses a press and releases lease and hand slot"
           >:: slot_stop_refuses_press_and_releases;
           "a tap after leaving is 409" >:: tap_after_leave_refused;
           "start after leaving reuses the persistent session"
           >:: start_after_leave_reuses_persistent_session;
           "a tap restarts the idle time" >:: tap_keeps_awake;
           "leaving while starting releases the hand slot"
           >:: leave_while_starting_releases_slot;
           "an ended session is started once more"
           >:: ended_session_started_again;
           "ending twice reads failed and frees the hand slot"
           >:: ended_twice_fails_and_frees_slot;
           "start after a failure starts anew"
           >:: start_after_failure_starts_anew;
           "a session's error is its daemon's line"
           >:: start_error_names_daemon_line;
           "a session takes any free port" >:: session_takes_any_port;
           "the press path" >:: action_of_press_path;
           "the watch path is removed" >:: watch_path_removed;
           "a tilt reaches the session's daemon" >:: stick_reaches_daemon;
           "a right-stick tilt reaches the daemon"
           >:: right_stick_reaches_daemon;
           "a tilt confirms the daemon's seq" >:: stick_confirms_seq;
           "a tilt past 1 is 400"
           >:: bad_stick_is_400 {|{"stick":"left","x":1.5,"y":0,"hold_ms":100}|};
           "a hold past 1000 ms is 400"
           >:: bad_stick_is_400 {|{"stick":"left","x":0,"y":1,"hold_ms":5000}|};
           "an unknown stick is 400"
           >:: bad_stick_is_400 {|{"stick":"middle","x":0,"y":1,"hold_ms":100}|};
           "a tilt before start is 409" >:: stick_not_started;
           "a tilt restarts the idle time" >:: stick_keeps_awake;
           "the stick path" >:: action_of_stick_path;
           "off refuses" >:: access_off;
           "no header refuses" >:: access_needs_header;
           "local refuses another machine" >:: local_refuses_remote;
           "local admits this machine" >:: local_admits_local;
           "lan admits another machine" >:: lan_admits_remote;
           "127.0.0.1 is loopback" >:: loopback_v4;
           "::1 is loopback" >:: loopback_v6;
           "a LAN address is not loopback" >:: lan_not_loopback;
           "a header is found in any case" >:: header_any_case;
           "the routes are 403 with control off" >:: route_off_forbidden;
           "GET /api/manual says off" >:: route_status_off;
           "GET /manual.js serves the panel" >:: route_serves_panel;
           "same-host origin allows watch port" >:: same_host_allows_watch_port;
           "same-host origin rejects other site"
           >:: same_host_rejects_other_site;
         ])
