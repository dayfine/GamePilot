(* Holds a console's claim as a session whose daemon listens on a given port,
   for test_hub_ui.mjs's manual control check: the fake daemon there stands in
   for the session's. Takes the claim, records the daemon, prints "held", and
   releases the claim when stdin closes. WATCH_PORT, when given, is the
   daemon's watch page, for the View check.
   hold_session.exe CLAIMS_ROOT CONSOLE DAEMON_PORT [WATCH_PORT] *)

open Console_claim

let daemon port watch_port : Claim_record.daemon =
  {
    pid = Unix.getpid ();
    port;
    watch_port;
    watch_token = None;
    log_dir = Filename.get_temp_dir_name ();
    daemon_mtime = None;
  }

let () =
  let root = Sys.argv.(1) and console = Sys.argv.(2) in
  let port = int_of_string Sys.argv.(3) in
  let watch_port =
    if Array.length Sys.argv > 4 then int_of_string_opt Sys.argv.(4) else None
  in
  match
    Claim.take ~root console ~kind:Claim_record.Session ~id:"manual-test"
      ~owner:"tester"
  with
  | Error e ->
      print_endline ("error " ^ e);
      exit 1
  | Ok held -> (
      match Claim.set_daemon held (Some (daemon port watch_port)) with
      | Error e ->
          print_endline ("error " ^ e);
          exit 1
      | Ok () ->
          print_endline "held";
          ignore (In_channel.input_all stdin);
          Claim.release held)
