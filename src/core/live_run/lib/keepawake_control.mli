(** Turning a console's keep-awake on or off now, from any entry point
    (docs/design/Console-Control.md, "Keep-awake"): the toggle is written to the
    console's [console.json] ({!Console_claim.Keepawake_toggle}) and the daemon
    its claim names is told at once ({!Daemon_keepawake}); a daemon started
    later under the claim is told as it starts ({!tell_new_daemon}). *)

(** What the console's daemon heard. *)
type told =
  | Told of Wire.Keepawake.setting  (** the daemon's setting in force now *)
  | No_daemon  (** none runs now: the next one on the console takes it *)
  | Not_told of string
      (** the daemon did not answer or refused, and why; the toggle stays saved
          for the next daemon *)

val wire_setting :
  Console_claim.Keepawake_toggle.setting -> Wire.Keepawake.setting
(** The setting as the daemon takes it: off is 0 seconds. *)

val check_key : string -> (unit, string) result
(** [Ok] for a key the daemon presses: a button's name, or ["RStickNudge"]. *)

val toggle :
  root:string ->
  string ->
  owner:string ->
  on:bool ->
  ?seconds:int ->
  ?key:string ->
  unit ->
  (Console_claim.Keepawake_toggle.setting * told, string) result
(** Turns keep-awake on or off on the console with claim key [key] under [root],
    as [owner] ({!Console_claim.Keepawake_toggle.turned} fills the seconds and
    key), and tells its daemon. [Error] for a bad key or seconds, or when
    [console.json] cannot be written. *)

val tell_new_daemon : Console_claim.Claim.held -> port:int -> told
(** A daemon just started under the claim on [port]: told the toggle in force,
    if any ({!No_daemon} when there is none to tell). *)

val describe_told : told -> string
(** What the daemon heard, as the CLI prints it. *)
