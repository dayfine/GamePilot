(** The run a [hello] names (protocol/v1, v1.29, "Run records"): the folder the
    connection's wire log, notes and frames go to until it disconnects, on a
    daemon that serves many runs (a console's session). *)

type json = Yojson.Safe.t
(** A decoded JSON value: [hello]'s [run] object. *)

(** Which frames the daemon records into the run's folder. *)
type record =
  | Frames  (** every second, as [--record] *)
  | No_record  (** none ([none] on the wire) *)
  | On_input  (** only while the connection drives ([on_input]) *)

type t = {
  folder : string;  (** the run's folder, absolute *)
  checkpoint : string;  (** its label *)
  record : record;
}
(** A run attached to the connection that names it. *)

val of_json : json -> (t, string) result
(** The [run] object; an unknown [record] is an [Error]. *)

val to_json : t -> json
(** The [run] object, as {!of_json} reads it. *)
