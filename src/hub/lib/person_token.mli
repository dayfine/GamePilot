(** The hub's person token: made when [gamepilot ui] starts and given only to
    its own page, which sends it back when it starts or resumes a run: that run
    is a person's (Run_gate). It stops mistakes and skipped rules, not a
    determined forger: any process here can read the page. It is never printed:
    not in a log, a run's record or command, nor the hub's JSON. *)

type t
(** A token. *)

val create : unit -> t
(** A new token from the system's entropy (128 bits, hex). *)

val of_string : string -> t
(** A given token, for tests. [""] matches nothing. *)

val header : string
(** ["X-Gamepilot-Person"]: the request header the page sends it in. *)

val matches : t -> string -> bool
(** Whether a request's header value is this token. *)

val placeholder : string
(** ["__GAMEPILOT_PERSON__"]: where index.html takes the token, in its
    [<meta name="gamepilot-person" content="...">]. *)

val embed : t -> string -> string
(** The page with each {!placeholder} replaced by the token. *)
