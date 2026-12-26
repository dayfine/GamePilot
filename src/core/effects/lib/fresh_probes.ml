type _ Effect.t += Held : string list Effect.t

let with_held (held : string list) f =
  let effc (type a) (eff : a Effect.t) :
      ((a, _) Effect.Deep.continuation -> _) option =
    match eff with
    | Held -> Some (fun k -> Effect.Deep.continue k held)
    | _ -> None
  in
  Effect.Deep.try_with f () { effc }

let is_held held (p : Wire.probe_spec) = List.mem p.id held

let first_of_each_id probes =
  List.fold_left
    (fun kept (p : Wire.probe_spec) ->
      if List.exists (fun (k : Wire.probe_spec) -> k.id = p.id) kept then kept
      else kept @ [ p ])
    [] probes

let not_held ~held probes =
  List.filter (fun p -> not (is_held held p)) (first_of_each_id probes)
