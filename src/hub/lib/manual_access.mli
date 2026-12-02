(** Who may drive a console from the hub (docs/design/Hub-Manual-Control.md,
    "Security"): manual control is off unless [gamepilot ui --manual-control]
    turns it on, and then only from this machine unless it says [lan]. Every
    request that moves a console also carries the header {!control_header},
    which a page on another site cannot send without a CORS preflight the hub
    never answers. *)

(** Where manual control is accepted from. *)
type access =
  | Local  (** a browser on this machine: 127.0.0.1 or ::1 *)
  | Lan  (** any machine that reaches the hub *)

val access_of_string : string -> (access, string) result
(** ["local"] or ["lan"], as [--manual-control] takes them. *)

val access_name : access -> string
(** {!access_of_string}'s word for it. *)

type caller = {
  local : bool;  (** the request came from this machine *)
  control_header : bool;  (** it carried {!control_header} set to ["1"] *)
}
(** What the hub knows of a request's sender. *)

val nobody : caller
(** A caller from another machine without the header: allowed nothing. *)

val control_header : string
(** ["X-GamePilot-Control"]. *)

val is_loopback : Unix.sockaddr -> bool
(** Whether a peer address is this machine (127.0.0.0/8, ::1, an IPv4-mapped
    loopback, or a Unix socket). *)

val may_drive : access option -> caller -> bool
(** Whether a caller's taps would be accepted, ignoring the header: the panel
    shows its Drive button only then. *)

val check : access option -> caller -> (unit, int * string) result
(** [Ok] when the caller may start, tap or leave; else [Error (403, why)]: off
    ([None]), no header, or another machine under {!Local}. *)

val is_manual_path : string -> bool
(** Whether a request path is a manual-control route ([/api/manual] or
    [/api/consoles/<id>/manual/<action>]). *)

val same_host_origin :
  host:string option -> origin:string option -> string option
(** [Some origin] when [origin] is an [http://] or [https://] URL on the same
    host as [host] (or both are loopback), so the watch page on another port
    of the same machine can reach the hub's manual routes without opening them
    to other sites. *)
