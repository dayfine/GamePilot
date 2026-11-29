(* A console's holder in its own process for test_console_stop: takes the
   claim, prints "held", then either ends when asked to stop ("cooperative")
   or never does ("wedged"), so the stop must force it. With "hold" or
   "hold-wedged" it holds the console through Console_hold, as a command does,
   so Ctrl-C (SIGINT) is its handler's. *)

open Console_claim

let backend : Live_run.Daemon_process.backend =
  Switch { serial = Some "/dev/cu.test-board"; frames = Capture "0" }

let through_console_hold ~root ~wedged =
  let body target =
    print_endline "held";
    while wedged || not (Live_run.Daemon_process.stop_asked target) do
      Unix.sleepf 0.05
    done
  in
  match
    Live_run.Console_hold.with_target ~root ~consoles:[] backend
      ~kind:Claim_record.Run ~id:"held-run" ~busy:print_endline body
  with
  | Ok () -> exit 0
  | Error e ->
      print_endline ("error " ^ e);
      exit 1

let () =
  match Sys.argv.(3) with
  | "hold" -> through_console_hold ~root:Sys.argv.(1) ~wedged:false
  | "hold-wedged" -> through_console_hold ~root:Sys.argv.(1) ~wedged:true
  | _ -> ()

let () =
  match
    Claim.take ~root:Sys.argv.(1) Sys.argv.(2) ~kind:Claim_record.Run
      ~id:"held-run" ~owner:"tester"
  with
  | Error e ->
      print_endline ("error " ^ e);
      exit 1
  | Ok held ->
      print_endline "held";
      let cooperative = Sys.argv.(3) = "cooperative" in
      while not (cooperative && Claim.stop_requested held) do
        Unix.sleepf 0.05
      done;
      Claim.release held
