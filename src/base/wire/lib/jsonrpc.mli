(** The JSON-RPC 2.0 envelope: requests carrying a call ({!Jsonrpc_call}),
    responses by id, and notifications ({!Jsonrpc_notification}). *)

type json = Yojson.Safe.t
(** A decoded JSON value: a whole message, or a result or error's data. *)

type error = { code : int; message : string; data : json option }
(** A JSON-RPC error answer: its [code] (e.g. {!Lease.held_code}), a message for
    a person, and the details some errors carry (a lease refusal's holder). *)

type request = { id : int; call : Jsonrpc_call.call }
(** A call with the id its response will carry. *)

type response = { id : int; outcome : (json, error) result }
(** The answer to the request with this [id]: its result object, or an error. *)

(** Any JSON-RPC message: a request, its response, or a notification. *)
type message =
  | Request of request  (** a call that wants an answer *)
  | Response of response  (** the answer to a request *)
  | Notification of Jsonrpc_notification.notification
      (** a message no one answers *)

val message_of_json : json -> (message, string) result
(** One decoded message; an unknown method or a malformed envelope or params is
    an [Error]. *)

val json_of_message : message -> json
(** One message, as {!message_of_json} reads it. *)

val message_of_string : string -> (message, string) result
(** One message from its JSON text; bad JSON is an [Error] too. *)

val string_of_message : message -> string
(** One message as one line of JSON text. *)
