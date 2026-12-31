(* Console_occupant (who holds a console's board outside GamePilot, from lsof
   output) and Console_view (where the View action's picture comes from, and
   the views the hub starts, over fake steps). *)

open OUnit2
open Matchers
open Ui_hub

let pa_serial = "/dev/cu.usbmodem5C940521411"
let a_serial = "/dev/cu.usbmodem5C630032771"

let switch ?(serial = Some pa_serial) ?capture_fourcc id :
    Console_config.console =
  {
    id;
    name = id;
    backend = Switch { serial; capture = "1"; capture_fourcc };
    watch_port = None;
  }

let mgba : Console_config.console =
  {
    id = "mgba";
    name = "mGBA";
    backend = Mgba { port = 47810 };
    watch_port = None;
  }

(* lsof -F pcn +c 0 on both consoles' ports, as on the lab Mac: our daemon on
   console A, the Pokémon Automation app on console B. *)
let lab_lsof =
  [
    "p40706";
    "cgamepilot_daemon";
    "f3";
    "n" ^ a_serial;
    "p80238";
    "cSerialPrograms";
    "f43";
    "n" ^ pa_serial;
  ]

let holders = Console_occupant.parse_lsof lab_lsof
let show_holders = [%show: (int * string * string) list]
let triple (h : Console_occupant.holder) = (h.pid, h.command, h.name)

let test_parse _ =
  assert_that (List.map triple holders)
    (equal_to ~printer:show_holders
       [
         (40706, "gamepilot_daemon", a_serial);
         (80238, "SerialPrograms", pa_serial);
       ])

let occupant_text console =
  Option.map Console_occupant.describe
    (Console_occupant.outside holders console)

let test_pa_occupies _ =
  assert_that
    (occupant_text (switch "console-b"))
    (is_some_and (equal_to "Pokémon Automation (SerialPrograms, pid 80238)"))

let test_own_daemon_is_not_outside _ =
  assert_that
    (occupant_text (switch ~serial:(Some a_serial) "console-a"))
    is_none

let test_no_serial _ =
  assert_that (occupant_text (switch ~serial:None "capture-only")) is_none

let test_mgba _ = assert_that (occupant_text mgba) is_none

let test_unknown_app _ =
  let hs = Console_occupant.parse_lsof [ "p7"; "cscreen"; "n" ^ pa_serial ] in
  assert_that
    (Option.map Console_occupant.describe
       (Console_occupant.outside hs (switch "console-b")))
    (is_some_and (equal_to "screen (pid 7)"))

let pa =
  {
    Console_occupant.pid = 80238;
    command = "SerialPrograms";
    app = "Pokémon Automation";
  }

let source_case name facts expected =
  name >:: fun _ ->
  let name = function
    | Ok (Console_view.Running p) -> "running " ^ string_of_int p
    | Ok (Window o) -> "window " ^ string_of_int o.pid
    | Ok (Capture { device; fourcc = None }) -> "capture " ^ device
    | Ok (Capture { device; fourcc = Some f }) -> "capture " ^ device ^ " " ^ f
    | Error _ -> "error"
  in
  assert_that (name (Console_view.choose facts)) (equal_to expected)

let facts ?watch_port ?occupant ?(held = false) console =
  { Console_view.console; watch_port; occupant; held }

let argv_case name source expected =
  name >:: fun _ ->
  assert_that
    (Console_view.daemon_argv ~daemon:"d" ~listen:"0.0.0.0" ~watch_port:47960
       source)
    (equal_to ~printer:[%show: string list] expected)

(* Fake steps: one console, a recorded list of what was started and stopped. *)
type world = {
  mutable now : int;
  mutable started : string list list;
  mutable stopped : int list;
  mutable alive : int list;
  mutable next_pid : int;
  mutable checked : int list;
  world_facts : Console_view.facts;
}

let fake_view_steps w : Console_view.view_steps =
  {
    facts = (fun _ -> Ok w.world_facts);
    free_port = (fun () -> Ok 47960);
    start_daemon =
      (fun ~console:_ argv ->
        w.started <- argv :: w.started;
        w.next_pid <- w.next_pid + 1;
        w.alive <- w.next_pid :: w.alive;
        Ok w.next_pid);
    stop_daemon =
      (fun pid ->
        w.stopped <- pid :: w.stopped;
        w.alive <- List.filter (( <> ) pid) w.alive);
    daemon_alive =
      (fun pid ->
        w.checked <- pid :: w.checked;
        List.mem pid w.alive);
    now_ms = (fun () -> w.now);
  }

let with_views ?(f = facts ~occupant:pa (switch "console-b")) body =
  let w =
    {
      now = 0;
      started = [];
      stopped = [];
      alive = [];
      next_pid = 100;
      checked = [];
      world_facts = f;
    }
  in
  body w
    (Console_view.create ~lease_ms:1000 ~daemon:"d" ~listen:"l"
       (fake_view_steps w))

let start v = Console_view.handle v "console-b" Start

let field key = function
  | Ok (`Assoc fs) -> List.assoc_opt key fs
  | Ok _ | Error _ -> None

let test_start_window _ =
  with_views (fun w v ->
      assert_that
        (field "source" (start v))
        (is_some_and (equal_to (`String "window")));
      assert_that (List.length w.started) (equal_to 1))

let test_renew_starts_once _ =
  with_views (fun w v ->
      ignore (start v);
      ignore (start v);
      assert_that (List.length w.started) (equal_to 1))

let test_running_starts_nothing _ =
  with_views
    ~f:(facts ~watch_port:47911 (switch "console-b"))
    (fun w v ->
      assert_that
        (field "watch_port" (start v))
        (is_some_and (equal_to (`Int 47911)));
      assert_that w.started (equal_to []))

let test_lease_expires _ =
  with_views (fun w v ->
      ignore (start v);
      w.now <- 2000;
      Console_view.sweep v;
      assert_that w.stopped (equal_to [ 101 ]))

let test_renewed_lease_kept _ =
  with_views (fun w v ->
      ignore (start v);
      w.now <- 900;
      ignore (start v);
      w.now <- 1800;
      Console_view.sweep v;
      assert_that w.stopped (equal_to []))

(* A stopped daemon is waited for (daemon_alive reaps it) until it is gone. *)
let test_stopped_reaped _ =
  with_views (fun w v ->
      ignore (start v);
      Console_view.release v "console-b";
      w.checked <- [];
      Console_view.sweep v;
      assert_that w.checked (equal_to [ 101 ]))

let test_release _ =
  with_views (fun w v ->
      ignore (start v);
      Console_view.release v "console-b";
      assert_that w.stopped (equal_to [ 101 ]))

let test_stop_reports _ =
  with_views (fun _ v ->
      ignore (start v);
      assert_that
        (field "stopped" (Console_view.handle v "console-b" Stop))
        (is_some_and (equal_to (`Bool true))))

let test_mgba_refused _ =
  with_views ~f:(facts mgba) (fun w v ->
      assert_that (Result.is_error (start v)) (equal_to true);
      assert_that w.started (equal_to []))

let path_case name path expected =
  name >:: fun _ ->
  let shown =
    Option.map
      (fun (id, a) -> (id, a = Console_view.Start))
      (Console_view.action_of_path path)
  in
  assert_that shown (equal_to ~printer:[%show: (string * bool) option] expected)

let () =
  run_test_tt_main
    ("console_view"
    >::: [
           "lsof output gives each holder" >:: test_parse;
           "the PA app on B's serial occupies it" >:: test_pa_occupies;
           "our own daemon is not outside" >:: test_own_daemon_is_not_outside;
           "a console with no serial has no occupant" >:: test_no_serial;
           "mGBA has no occupant" >:: test_mgba;
           "an unknown app goes by its process name" >:: test_unknown_app;
           source_case "a GamePilot daemon's page comes first"
             (facts ~watch_port:47911 ~occupant:pa (switch "console-b"))
             "running 47911";
           source_case "an occupied console shows the app's window"
             (facts ~occupant:pa (switch "console-b"))
             "window 80238";
           source_case "a free Switch shows its capture card"
             (facts (switch "console-b"))
             "capture 1";
           source_case "a free Switch carries its capture_fourcc"
             (facts (switch ~capture_fourcc:"YUYV" "console-b"))
             "capture 1 YUYV";
           source_case "mGBA with no daemon has no picture" (facts mgba) "error";
           source_case "a held console's card is left to its run"
             (facts ~held:true (switch "console-b"))
             "error";
           argv_case "a window view takes no input" (Console_view.Window pa)
             [
               "d";
               "--backend";
               "view";
               "--window-pid";
               "80238";
               "--crop";
               "auto";
               "--source";
               "SerialPrograms";
               "--port";
               "0";
               "--watch-port";
               "47960";
               "--listen";
               "0.0.0.0";
             ];
           argv_case "a capture view has no board, recording or keep-awake"
             (Console_view.Capture { device = "1"; fourcc = None })
             [
               "d";
               "--backend";
               "switch";
               "--capture";
               "1";
               "--no-record";
               "--keepawake";
               "0";
               "--port";
               "0";
               "--watch-port";
               "47960";
               "--listen";
               "0.0.0.0";
             ];
           argv_case "a capture view passes --capture-fourcc when configured"
             (Console_view.Capture { device = "1"; fourcc = Some "YUYV" })
             [
               "d";
               "--backend";
               "switch";
               "--capture";
               "1";
               "--capture-fourcc";
               "YUYV";
               "--no-record";
               "--keepawake";
               "0";
               "--port";
               "0";
               "--watch-port";
               "47960";
               "--listen";
               "0.0.0.0";
             ];
           argv_case "a daemon's page needs no daemon" (Console_view.Running 1)
             [];
           ( "a watch URL's port" >:: fun _ ->
             assert_that
               (Console_view.port_of_url "http://127.0.0.1:47911/")
               (is_some_and (equal_to 47911)) );
           "View starts the window daemon" >:: test_start_window;
           "a renewal starts nothing new" >:: test_renew_starts_once;
           "a running daemon's page starts nothing"
           >:: test_running_starts_nothing;
           "an unrenewed view is stopped" >:: test_lease_expires;
           "a renewed view is kept" >:: test_renewed_lease_kept;
           "release stops the hub's view daemon" >:: test_release;
           "a stopped view daemon is reaped" >:: test_stopped_reaped;
           "Stop says it stopped a view" >:: test_stop_reports;
           "mGBA with no daemon is refused" >:: test_mgba_refused;
           path_case "the view start path" "/api/consoles/b/view/start"
             (Some ("b", true));
           path_case "the view stop path" "/api/consoles/b/view/stop"
             (Some ("b", false));
           path_case "another path" "/api/consoles/b/manual/start" None;
         ])
