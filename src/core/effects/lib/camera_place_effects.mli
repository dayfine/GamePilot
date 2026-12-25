(** The effects a program needs to read where the camera stands while it walks
    ([core.camera_place@1]): the maps go up before the walk, and the probe is
    given other maps during it without holding the program up. *)

type map_hash = string
(** An uploaded map as the daemon names it; {!Wire.Camera_place.params} takes
    it. It is valid for the rest of the connection. *)

type _ Effect.t +=
  | Upload_map : { points : string; descriptors : string } -> map_hash Effect.t
        (** {!upload_map}: uploads a map of 3D points and returns its hash. *)
  | Swap : Wire.probe_spec list -> unit Effect.t
        (** {!swap}: puts probes in the place of those with their ids. *)

val upload_map : points:string -> descriptors:string -> map_hash
(** Uploads the map with these bytes ([probe.upload_point_map]: n x 3 float32, n
    x 128 bytes). As with {!Effects.upload_template}, the handler sends each map
    once per connection. *)

val swap : Wire.probe_spec list -> unit
(** Puts these probes in the place of those with their ids. Call it inside the
    [with_probes] that holds the ids: nothing checks that, and a probe under an
    id not held stays subscribed. Returns at the daemon's answer; a read under
    way is lost, and there is no result until a new probe gives one. *)
