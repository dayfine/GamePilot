(* The child test_detach starts detached: prints each argument on its own
   line, then "done". *)
let () =
  Array.iteri (fun i a -> if i > 0 then print_endline a) Sys.argv;
  print_endline "done"
