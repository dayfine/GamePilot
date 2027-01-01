(* Console_status and the hub's claim routes: a console's claim in
   GET /api/consoles, a launch refused on a held console, and the console
   Stop path. Claims are taken in this process under a temp runs dir. *)

open OUnit2
open Matchers
open Ui_hub
module Claim = Console_claim.Claim

let temp_dir () =
  let dir = Filename.temp_file "hub_claims_" "" in
  Sys.remove dir;
  Unix.mkdir dir 0o755;
  dir

let mgba_console =
  {|{"id":"mgba","name":"Local mGBA","backend":"mgba","mgba_port":47810}|}

(* A hub over a temp runs dir with one mGBA console configured. *)
let with_hub body =
  let dir = temp_dir () in
  let mgr =
    Run_manager.create
      ~config_path:(Filename.concat dir "consoles.json")
      ~runs_dir:dir ()
  in
  ignore (Http_router.route mgr "POST" "/api/consoles" mgba_console);
  body dir mgr

let hold dir =
  Claim.take
    ~root:(Filename.concat dir ".consoles")
    "mgba" ~kind:Console_claim.Claim_record.Run ~id:"supplies-1" ~owner:"tester"

let member key = function `Assoc fs -> List.assoc_opt key fs | _ -> None

(* GET /api/consoles: the first console's [field]. *)
let console_field mgr field =
  let _, _, body = Http_router.route mgr "GET" "/api/consoles" "" in
  match member "consoles" (Yojson.Safe.from_string body) with
  | Some (`List (c :: _)) -> member field c
  | _ -> None

let test_free_claim _ =
  with_hub (fun _ mgr ->
      assert_that
        (console_field mgr "claim")
        (is_some_and (equal_to (`Assoc [ ("state", `String "free") ]))))

let test_held_status _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      assert_that
        (console_field mgr "status")
        (is_some_and (equal_to (`String "running"))))

let test_held_owner _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      assert_that
        (Option.bind (console_field mgr "claim") (member "owner"))
        (is_some_and (equal_to (`String "tester"))))

let test_no_token _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      assert_that
        (Option.bind (console_field mgr "claim") (member "watch_token"))
        is_none)

let launch = {|{"console":"mgba","program":"frlg.supplies"}|}

let test_launch_refused _ =
  with_hub (fun dir mgr ->
      let _held = hold dir in
      let code, _, _ = Http_router.route mgr "POST" "/api/runs" launch in
      assert_that code (equal_to 409))

let test_stop_free _ =
  with_hub (fun _ mgr ->
      let code, _, _ =
        Http_router.route mgr "POST" "/api/consoles/mgba/stop" ""
      in
      assert_that code (equal_to 404))

(* The keep-awake toggle (Keepawake_api): the console's [keepawake] in
   GET /api/consoles, the toggle route, and a watch page's lookup. No daemon
   runs: the toggle is saved for the next one. *)
let keepawake_on mgr = Option.bind (console_field mgr "keepawake") (member "on")

let test_no_toggle_at_first _ =
  with_hub (fun _ mgr ->
      assert_that (console_field mgr "keepawake") (is_some_and (equal_to `Null)))

let test_toggle_off_shows _ =
  with_hub (fun _ mgr ->
      let code, _, _ =
        Http_router.route mgr "POST" "/api/consoles/mgba/keepawake?on=0" ""
      in
      assert_that
        (code, keepawake_on mgr)
        (pair (equal_to 200) (is_some_and (equal_to (`Bool false)))))

let test_toggle_says_no_daemon _ =
  with_hub (fun _ mgr ->
      let _, _, body =
        Http_router.route mgr "POST" "/api/consoles/mgba/keepawake?on=1" ""
      in
      assert_that
        (member "daemon" (Yojson.Safe.from_string body))
        (is_some_and
           (matching
              (function `String s -> Some s | _ -> None)
              (contains_substring "no daemon"))))

(* A session's daemon serves its watch page on 47913. *)
let hold_with_watch dir =
  match hold dir with
  | Ok held ->
      ignore
        (Claim.set_daemon held
           (Some
              {
                pid = 1;
                port = 47950;
                watch_port = Some 47913;
                watch_token = None;
                log_dir = dir;
                daemon_mtime = None;
              }));
      held
  | Error e -> failwith e

let test_lookup_by_watch_port _ =
  with_hub (fun dir mgr ->
      let held = hold_with_watch dir in
      let code, _, body =
        Http_router.route mgr "GET" "/api/keepawake?watch_port=47913" ""
      in
      Claim.release held;
      assert_that
        (code, member "console" (Yojson.Safe.from_string body))
        (pair (equal_to 200) (is_some_and (equal_to (`String "mgba")))))

let test_lookup_unknown_port _ =
  with_hub (fun _ mgr ->
      let code, _, _ =
        Http_router.route mgr "GET" "/api/keepawake?watch_port=47999" ""
      in
      assert_that code (equal_to 404))

let toggle_path_case name path expected =
  name >:: fun _ ->
  assert_that
    (Keepawake_api.toggle_of_path path)
    (equal_to ~printer:[%show: (string * bool) option] expected)

let cross_origin_case name path expected =
  name >:: fun _ ->
  assert_that (Keepawake_api.cross_origin path) (equal_to expected)

let path_case name path expected =
  name >:: fun _ ->
  assert_that
    (Console_stop_path.console_of_path path)
    (equal_to ~printer:[%show: (string * bool) option] expected)

let status_case name ?slot claim ~ready ~active expected =
  name >:: fun _ ->
  assert_that
    (Console_status.status ?slot ~claim ~ready ~active ())
    (equal_to expected)

let session : Claim.state =
  Held
    {
      key = "b";
      holder =
        {
          kind = Session;
          id = "b-session";
          owner = "hub";
          pid = 1;
          since_ms = 0;
          daemon =
            Some
              {
                pid = 2;
                port = 47950;
                watch_port = Some 47913;
                watch_token = None;
                log_dir = "/tmp/sess";
                daemon_mtime = None;
              };
          args = [];
        };
      stop_asked_by = None;
    }

let hold_session dir =
  Claim.take
    ~root:(Filename.concat dir ".consoles")
    "mgba" ~kind:Console_claim.Claim_record.Session ~id:"mgba-session"
    ~owner:"hub"

let with_slot ?run_folder dir ~kind ~id ~owner body =
  let root = Filename.concat dir ".consoles" in
  match
    Live_run.Run_slot.acquire ?run_folder ~root "mgba" ~kind ~id ~owner ()
  with
  | Ok h -> Fun.protect ~finally:(fun () -> Live_run.Run_slot.release h) body
  | Error _ -> failwith "failed to acquire test slot"

let test_session_idle_hub_and_describe _ =
  with_hub (fun dir mgr ->
      let held = Result.get_ok (hold_session dir) in
      Fun.protect
        ~finally:(fun () -> Claim.release held)
        (fun () ->
          assert_that
            (console_field mgr "status")
            (is_some_and (equal_to (`String "session")));
          assert_that (console_field mgr "slot") (is_some_and (equal_to `Null)));
      assert_that
        (Console_status.describe_state session)
        (all_of
           [
             contains_substring "session, idle";
             contains_substring "b-session";
             contains_substring "watch http://127.0.0.1:47913/";
           ]))

let test_session_run_slot_hub_and_describe _ =
  with_hub (fun dir mgr ->
      let root = Filename.concat dir ".consoles" in
      let held = Result.get_ok (hold_session dir) in
      Fun.protect
        ~finally:(fun () -> Claim.release held)
        (fun () ->
          with_slot ~run_folder:"/runs/2026-12-31-supplies-1" dir
            ~kind:Live_run.Run_slot.Run ~id:"supplies-7" ~owner:"alice"
            (fun () ->
              ignore
                (Live_run.Run_slot.request_stop ~root "mgba" ~owner:"phone");
              assert_that
                (console_field mgr "status")
                (is_some_and (equal_to (`String "running")));
              let slot = console_field mgr "slot" in
              assert_that
                (Option.bind slot (member "kind"))
                (is_some_and (equal_to (`String "run")));
              assert_that
                (Option.bind slot (member "id"))
                (is_some_and (equal_to (`String "supplies-7")));
              assert_that
                (Option.bind slot (member "owner"))
                (is_some_and (equal_to (`String "alice")));
              assert_that
                (Option.bind slot (member "run_folder"))
                (is_some_and (equal_to (`String "/runs/2026-12-31-supplies-1")));
              assert_that
                (Option.bind slot (member "stop_asked_by"))
                (is_some_and (equal_to (`String "phone")));
              let code, _, body =
                Http_router.route mgr "POST" "/api/runs" launch
              in
              assert_that code (equal_to 409);
              assert_that body (contains_substring "run supplies-7 (alice)");
              let parsed_slot = Console_status.read_slot ~root "mgba" in
              assert_that
                (Console_status.describe_state ?slot:parsed_slot session)
                (all_of
                   [
                     contains_substring "run supplies-7";
                     contains_substring "owner alice";
                     contains_substring "folder /runs/2026-12-31-supplies-1";
                     contains_substring "stop asked by phone";
                     contains_substring "watch http://127.0.0.1:47913/";
                   ]))))

let test_session_hand_slot_hub_and_describe _ =
  with_hub (fun dir mgr ->
      let root = Filename.concat dir ".consoles" in
      let held = Result.get_ok (hold_session dir) in
      Fun.protect
        ~finally:(fun () -> Claim.release held)
        (fun () ->
          with_slot dir ~kind:Live_run.Run_slot.Hand ~id:"hand-1" ~owner:"bob"
            (fun () ->
              assert_that
                (console_field mgr "status")
                (is_some_and (equal_to (`String "hand")));
              let slot = console_field mgr "slot" in
              assert_that
                (Option.bind slot (member "kind"))
                (is_some_and (equal_to (`String "hand")));
              assert_that
                (Option.bind slot (member "owner"))
                (is_some_and (equal_to (`String "bob")));
              let code, _, body =
                Http_router.route mgr "POST" "/api/runs" launch
              in
              assert_that code (equal_to 409);
              assert_that body (contains_substring "driven by bob");
              let parsed_slot = Console_status.read_slot ~root "mgba" in
              assert_that
                (Console_status.describe_state ?slot:parsed_slot session)
                (all_of
                   [
                     contains_substring "driven by bob";
                     contains_substring "watch http://127.0.0.1:47913/";
                   ]))))

let test_disk_floor_line _ =
  let module D = Run_record.Disk_floor in
  assert_that (Console_status.disk_floor_line (D.Ok { free_gib = 80. })) is_none;
  assert_that (Console_status.disk_floor_line (D.Unknown "df failed")) is_none;
  assert_that
    (Console_status.disk_floor_line (D.Low { free_gib = 25.; warn_gib = 50. }))
    (is_some_and
       (all_of
          [
            contains_substring "WARNING:";
            contains_substring "25.00 GiB";
            contains_substring "gamepilot runs gc --apply";
          ]));
  assert_that
    (Console_status.disk_floor_line
       (D.Full { free_gib = 4.; refuse_gib = 10. }))
    (is_some_and
       (all_of
          [
            contains_substring "DISK FULL:";
            contains_substring "4.00 GiB";
            contains_substring "gamepilot runs gc --apply";
          ]))

let test_disk_floor_json _ =
  let module D = Run_record.Disk_floor in
  let ok_j = Console_status.disk_floor_json (D.Ok { free_gib = 80. }) in
  assert_that (member "status" ok_j) (is_some_and (equal_to (`String "ok")));
  assert_that (member "free_gib" ok_j) (is_some_and (equal_to (`Float 80.)));
  let warn_j =
    Console_status.disk_floor_json (D.Low { free_gib = 25.; warn_gib = 50. })
  in
  assert_that (member "status" warn_j) (is_some_and (equal_to (`String "warn")));
  assert_that (member "message" warn_j)
    (is_some_and
       (matching
          (function `String s -> Some s | _ -> None)
          (contains_substring "25.00 GiB")));
  let ref_j =
    Console_status.disk_floor_json (D.Full { free_gib = 4.; refuse_gib = 10. })
  in
  assert_that (member "status" ref_j)
    (is_some_and (equal_to (`String "refuse")));
  let unk_j = Console_status.disk_floor_json (D.Unknown "no df") in
  assert_that (member "status" unk_j)
    (is_some_and (equal_to (`String "unknown")));
  assert_that (member "free_gib" unk_j) (is_some_and (equal_to `Null));
  let off_j =
    Console_status.disk_floor_for_runs_dir
      ~getenv:(fun k -> if k = D.off_env then Some "off" else None)
      ~free_bytes:(fun _ -> Stdlib.Ok 0L)
      "/fake/runs"
  in
  assert_that (member "status" off_j) (is_some_and (equal_to (`String "ok")))

let test_consoles_endpoint_has_disk_floor _ =
  with_hub (fun _ mgr ->
      let code, _, body = Http_router.route mgr "GET" "/api/consoles" "" in
      assert_that code (equal_to 200);
      let disk = member "disk_floor" (Yojson.Safe.from_string body) in
      assert_that
        (Option.bind disk (member "status"))
        (is_some_and
           (matching
              (function
                | `String ("ok" | "warn" | "refuse" | "unknown") -> Some true
                | _ -> None)
              (equal_to true)));
      assert_that
        (Option.bind disk (member "message"))
        (is_some_and
           (matching
              (function `String s -> Some (s <> "") | _ -> None)
              (equal_to true))))

let () =
  run_test_tt_main
    ("console_status"
    >::: [
           "a free console's claim is free" >:: test_free_claim;
           "a held console reads running" >:: test_held_status;
           "a held console names its owner" >:: test_held_owner;
           "the claim's Stop token is not shown" >:: test_no_token;
           "a launch on a held console is a 409" >:: test_launch_refused;
           "Stop on a free console is a 404" >:: test_stop_free;
           path_case "a console's Stop path" "/api/consoles/b/stop"
             (Some ("b", false));
           path_case "?force=1 forces" "/api/consoles/b/stop?force=1"
             (Some ("b", true));
           path_case "a run's Stop path is not a console's"
             "/api/runs/run-1/stop" None;
           path_case "a nested ID is not a console" "/api/consoles/a/b/stop"
             None;
           "no keep-awake toggle at first" >:: test_no_toggle_at_first;
           "a toggle off shows on the console" >:: test_toggle_off_shows;
           "a toggle with no daemon says so" >:: test_toggle_says_no_daemon;
           "a watch page finds its console by port"
           >:: test_lookup_by_watch_port;
           "no console on a port is a 404" >:: test_lookup_unknown_port;
           toggle_path_case "on=1 turns it on" "/api/consoles/b/keepawake?on=1"
             (Some ("b", true));
           toggle_path_case "on=0 turns it off" "/api/consoles/b/keepawake?on=0"
             (Some ("b", false));
           toggle_path_case "no on is no toggle" "/api/consoles/b/keepawake"
             None;
           cross_origin_case "the toggle answers a watch page"
             "/api/consoles/b/keepawake?on=0" true;
           cross_origin_case "the lookup answers a watch page"
             "/api/keepawake?watch_port=47913" true;
           cross_origin_case "the console list does not" "/api/consoles" false;
           status_case "a session reads session" session ~ready:true
             ~active:false "session";
           status_case "an unreadable claim reads held" (Held_unread "bad")
             ~ready:true ~active:false "held";
           status_case "a free console with a hub run reads running" Free
             ~ready:true ~active:true "running";
           status_case "a free unplugged console reads offline" Free
             ~ready:false ~active:false "offline";
           "a session with a free slot reads session, idle"
           >:: test_session_idle_hub_and_describe;
           "a session with a Run slot reads running and reports folder and stop"
           >:: test_session_run_slot_hub_and_describe;
           "a session with a Hand slot reads hand and driven by owner"
           >:: test_session_hand_slot_hub_and_describe;
           "disk_floor_line omits ok/unknown and formats warn/refuse"
           >:: test_disk_floor_line;
           "disk_floor_json encodes status, free_gib, message and off env"
           >:: test_disk_floor_json;
           "GET /api/consoles includes disk_floor object"
           >:: test_consoles_endpoint_has_disk_floor;
         ])
