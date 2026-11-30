(* A fake daemon clock for Trigger_wait's tests: [Effects.now] reads it and
   every await moves it by its timeout (Trigger_wait polls every 500 ms), so
   long waits end at once. Subscriptions and leases are accepted, no capture
   gaps are reported, and frames carry no probes; batches finish at the
   current time. *)

let done_at t_ms : Wire.batch_done = { batch_id = "b"; seq = 0; t_ms }

(* Runs [f] on the clock [t] (moved in place). With [presses], each submit_at's
   start time is recorded there and the clock moves on to it, as the press
   waits for its time. *)
let run ?presses ~t f =
  Effect.Deep.match_with f ()
    {
      retc = Fun.id;
      exnc = raise;
      effc =
        (fun (type a) (eff : a Effect.t) ->
          let reply (v : a) =
            Some
              (fun (k : (a, _) Effect.Deep.continuation) ->
                Effect.Deep.continue k v)
          in
          match eff with
          | Effects.Now -> reply (Float.add !t 0.)
          | Effects.Await (pred, timeout_ms) ->
              t := !t +. float_of_int timeout_ms;
              let frame : Wire.frame = { seq = 0; t_ms = !t; probes = [] } in
              reply
                (if pred frame then Effects.Holds frame else Effects.Timeout)
          | Effects.Subscribe specs ->
              reply (List.map (fun (p : Wire.probe_spec) -> p.id) specs)
          | Effects.Unsubscribe ids -> reply ids
          | Effects.Renew_lease _ -> reply ()
          | Effects.Show_log _ -> reply ()
          | Effects.Take_gaps -> reply []
          | Effects.Submit _ -> reply (done_at !t)
          | Effects.Submit_at (at, _) ->
              Option.iter
                (fun presses ->
                  presses := at :: !presses;
                  t := Float.max !t at)
                presses;
              reply (done_at !t)
          | _ -> None);
    }

(* [run] on a clock that starts at [t0]. *)
let with_clock ?presses ~t0 f = run ?presses ~t:(ref t0) f
