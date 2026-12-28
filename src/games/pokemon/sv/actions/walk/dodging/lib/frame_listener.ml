type walk = {
  estimate : Sv_place.Walk_estimate.t ref;
  course : t_ms:float -> float option;
}

type t = {
  probes : Wire.probe_spec list;
  begins : walk -> unit;
  saw : Effects.measurements -> unit;
  ended : unit -> unit;
}
