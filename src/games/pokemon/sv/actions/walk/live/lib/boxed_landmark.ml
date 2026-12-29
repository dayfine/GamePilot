module type Reader = sig
  val read_by : string
  val probes : picture:Wire.box -> Wire.probe_spec list
  val read : Effects.measurements -> Switch.Native_box.t option
end

module Make (R : Reader) = struct
  type t = Landmark_sight.t option

  let read_by = R.read_by
  let none = None
  let begins t = t
  let probes _ ~picture = R.probes ~picture

  let look t ~camera (m : Effects.measurements) =
    match R.read m with
    | Some box -> Some (Landmark_sight.of_box ~camera ~at_ms:m.t_ms box)
    | None -> t

  let last t = t
end
