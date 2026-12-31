(* Daemon_process: what a started daemon is told, through a stand-in daemon (a
   shell script that prints its arguments and the ready line), and who holds a
   port a daemon could not bind (Open_files, a socket this test listens on).
   POSIX only: Windows runs no shell script and has no lsof. *)

open OUnit2
open Matchers

let posix = not Sys.win32
let has_lsof () = posix && Sys.command "command -v lsof >/dev/null 2>&1" = 0

let stand_in () =
  let path = Filename.temp_file "fake_daemon_" ".sh" in
  Out_channel.with_open_bin path (fun oc ->
      output_string oc
        "#!/bin/sh\n\
         echo \"args: $*\"\n\
         echo \"daemon: listening on 127.0.0.1:12345\"\n\
         exec sleep 30\n");
  Unix.chmod path 0o755;
  path

let started_args ?(target = Daemon_process.dry_run (Replay "clip.avi")) () =
  let dir = Filename.temp_dir "daemon_process_" "" in
  let out_file = Filename.concat dir "daemon.out" in
  match
    Daemon_process.start ~daemon:(stand_in ()) ~target ~port:0
      ~wire_log:(Filename.concat dir "wire.jsonl")
      ~out_file ~checkpoint:"01" ()
  with
  | Error e -> Error e
  | Ok d ->
      Unix.kill d.pid Sys.sigkill;
      ignore (Unix.waitpid [] d.pid);
      Ok (In_channel.with_open_bin out_file In_channel.input_all)

let test_backend_args_fourcc _ =
  let without =
    Daemon_process.Switch
      {
        serial = Some "/dev/ttyACM0";
        frames = Capture { device = "/dev/video0"; fourcc = None };
      }
  in
  let with_yuyv =
    Daemon_process.Switch
      {
        serial = Some "/dev/ttyACM0";
        frames = Capture { device = "/dev/video0"; fourcc = Some "YUYV" };
      }
  in
  assert_that
    (Daemon_process.backend_args without)
    (elements_are
       (List.map equal_to
          [
            "--backend";
            "switch";
            "--serial";
            "/dev/ttyACM0";
            "--capture";
            "/dev/video0";
          ]));
  assert_that
    (Daemon_process.backend_args with_yuyv)
    (elements_are
       (List.map equal_to
          [
            "--backend";
            "switch";
            "--serial";
            "/dev/ttyACM0";
            "--capture";
            "/dev/video0";
            "--capture-fourcc";
            "YUYV";
          ]))

let test_started_with_fourcc _ =
  skip_if (not posix) "POSIX only";
  let with_yuyv =
    Daemon_process.dry_run
      (Capture { device = "/dev/video0"; fourcc = Some "YUYV" })
  in
  let without =
    Daemon_process.dry_run (Capture { device = "/dev/video0"; fourcc = None })
  in
  assert_that
    (started_args ~target:with_yuyv ())
    (is_ok_and_holds
       (contains_substring "--capture /dev/video0 --capture-fourcc YUYV"));
  assert_that
    (started_args ~target:without ())
    (is_ok_and_holds
       (all_of
          [
            contains_substring "--capture /dev/video0";
            not_ (contains_substring "--capture-fourcc");
          ]))

let test_holder_pid _ =
  skip_if (not posix) "POSIX only";
  assert_that (started_args ())
    (is_ok_and_holds
       (contains_substring ("--holder-pid " ^ string_of_int (Unix.getpid ()))))

(* The dune file sets GAMEPILOT_OCR_MODEL. *)
let test_ocr_model _ =
  skip_if (not posix) "POSIX only";
  assert_that (started_args ())
    (is_ok_and_holds (contains_substring "--ocr-model /models/chinese"))

let test_port_holder _ =
  skip_if (not (has_lsof ())) "needs lsof";
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.bind fd (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
  Unix.listen fd 1;
  let port =
    match Unix.getsockname fd with Unix.ADDR_INET (_, p) -> p | _ -> 0
  in
  let holder = Open_files.on_port port in
  Unix.close fd;
  assert_that
    (Option.map (fun (o : Open_files.t) -> o.pid) holder)
    (is_some_and (equal_to (Unix.getpid ())))

let test_command_of_self _ =
  skip_if (not (has_lsof ())) "needs lsof";
  assert_that (Open_files.command_of (Unix.getpid ())) (is_some_and __)

let () =
  run_test_tt_main
    ("daemon_process"
    >::: [
           "backend_args includes --capture-fourcc only when set"
           >:: test_backend_args_fourcc;
           "a started daemon receives --capture-fourcc only when set"
           >:: test_started_with_fourcc;
           "a daemon is told its holder's PID" >:: test_holder_pid;
           "a daemon is told the OCR model's folder" >:: test_ocr_model;
           "the process on a port is found" >:: test_port_holder;
           "a process's name is found" >:: test_command_of_self;
         ])
