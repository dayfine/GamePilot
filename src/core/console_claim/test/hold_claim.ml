(* Holds a console's claim in its own process for test_console_claim: takes
   it, prints "held" (or the error), and releases it when stdin closes. *)

open Console_claim

let () =
  match
    Claim.take ~root:Sys.argv.(1) Sys.argv.(2) ~kind:Claim_record.Run
      ~id:"other-run" ~owner:"other"
  with
  | Error e ->
      print_endline ("error " ^ e);
      exit 1
  | Ok held ->
      print_endline "held";
      ignore (In_channel.input_all stdin);
      Claim.release held
