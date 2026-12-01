let wait_ms = 500

let read () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:wait_ms (fun (m : Effects.measurements) ->
        m.t_ms > t0)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()
