type map_hash = string

type _ Effect.t +=
  | Upload_map : { points : string; descriptors : string } -> map_hash Effect.t
  | Swap : Wire.probe_spec list -> unit Effect.t

let upload_map ~points ~descriptors =
  Effect.perform (Upload_map { points; descriptors })

let swap probes = Effect.perform (Swap probes)
