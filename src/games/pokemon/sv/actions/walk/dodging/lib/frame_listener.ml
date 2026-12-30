type walk = {
  estimate : Sv_place.Walk_estimate.t ref;
  course : t_ms:float -> float option;
  downhill : bool;
}

type t = {
  begins : walk -> unit;
  probes : unit -> Wire.probe_spec list;
  saw : Effects.measurements -> unit;
  ended : unit -> unit;
}
