(* Holds a console's run slot in its own process for test_run_slot: acquires
   the slot, prints "held <pid>" (or an error), waits until stdin closes, and then
   either releases cleanly ("release") or exits without releasing ("crash"). *)

open Live_run

let kind_of = function "hand" -> Run_slot.Hand | _ -> Run_slot.Run

let () =
  let root = Sys.argv.(1) in
  let key = Sys.argv.(2) in
  let kind = kind_of Sys.argv.(3) in
  let id = Sys.argv.(4) in
  let owner = Sys.argv.(5) in
  let mode = if Array.length Sys.argv > 6 then Sys.argv.(6) else "release" in
  match Run_slot.acquire ~root key ~kind ~id ~owner () with
  | Error (Run_slot.Busy info) ->
      print_endline ("busy " ^ info.id);
      exit 1
  | Error (Run_slot.Io msg) ->
      print_endline ("io " ^ msg);
      exit 1
  | Ok handle ->
      Printf.printf "held %d\n" (Unix.getpid ());
      flush stdout;
      ignore (In_channel.input_all stdin);
      if mode <> "crash" then Run_slot.release handle
