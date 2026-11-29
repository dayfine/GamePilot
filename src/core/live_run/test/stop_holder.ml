(* A console's holder in its own process for test_console_stop: takes the
   claim, prints "held", then either ends when asked to stop ("cooperative")
   or never does ("wedged"), so the stop must force it. *)

open Console_claim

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
