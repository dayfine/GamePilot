(** The results of the calls that set probes up: [probe.upload_template],
    [probe.upload_point_map], [subscribe] and [unsubscribe]. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a call's result. *)

val upload_template_result_of_json : json -> (string, string) result
(** The [probe.upload_template] result: the template's hash, which template
    probes name. *)

val json_of_upload_template_result : string -> json
(** The [probe.upload_template] result, as {!upload_template_result_of_json}
    reads it. *)

val upload_point_map_result_of_json : json -> (string, string) result
(** The [probe.upload_point_map] result: the map's hash. *)

val json_of_upload_point_map_result : string -> json
(** The [probe.upload_point_map] result, as {!upload_point_map_result_of_json}
    reads it. *)

val subscribe_result_of_json : json -> (string list, string) result
(** The [subscribe] result: the ids of the probes now subscribed. *)

val json_of_subscribe_result : string list -> json
(** The [subscribe] result, [{"subscribed": [ids]}]. *)

val unsubscribe_result_of_json : json -> (string list, string) result
(** The [unsubscribe] result: the ids that were subscribed and are now removed.
*)

val json_of_unsubscribe_result : string list -> json
(** The [unsubscribe] result, [{"unsubscribed": [ids]}]. *)
