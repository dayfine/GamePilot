(** Who may take a console (docs/design/Console-Control.md, "Sessions and manual
    work", "Reservations"): Off, saved in the claim's [off.json], and a
    reservation for one owner, in [reserve.json]. Both outlive reboots, and each
    change is a line in the claim's history. Off runs nothing; a reserved
    console runs its owner's work, and anyone else's only with an override,
    which is logged while the reservation stays. *)

type off = { by : string; at_ms : int; note : string }
(** Who turned the console off, when (Unix ms), and why. *)

type reservation = {
  for_owner : string;
  by : string;
  at_ms : int;
  note : string;
}
(** Whom the console is lent to, by whom, when, and why. *)

val off : root:string -> string -> (off option, string) result
(** The console's Off, if it is off. [Error] when [off.json] cannot be read. *)

val turn_off :
  root:string -> string -> owner:string -> note:string -> (unit, string) result
(** Turns the console off as [owner]; a console already off gets the new note.
*)

val turn_on : root:string -> string -> owner:string -> (unit, string) result
(** Turns the console back on. [Error] when it is not off. *)

val reservation : root:string -> string -> (reservation option, string) result
(** The console's reservation, if any. *)

val reserve :
  root:string ->
  string ->
  for_owner:string ->
  owner:string ->
  note:string ->
  (unit, string) result
(** Lends the console to [for_owner] alone, replacing any reservation. *)

val end_reservation :
  root:string -> string -> owner:string -> (unit, string) result
(** Ends the console's reservation. [Error] when it has none. *)

val admit :
  root:string ->
  string ->
  owner:string ->
  override:bool ->
  (unit, string) result
(** Whether [owner] may take the console now: [Error] with the Off's or the
    reservation's who, when and note when not. An override lets [owner] use a
    console reserved for someone else (recorded in the history); it never passes
    Off. *)

val override_env : string
(** ["GAMEPILOT_OVERRIDE"]: set to ["1"] by [--override]. *)

val override_requested : ?getenv:(string -> string option) -> unit -> bool
(** Whether [$GAMEPILOT_OVERRIDE] is ["1"]. *)

val date_time : int -> string
(** A time in ms since the epoch as local [YYYY-MM-DD HH:MM], as refusals and
    [console status] show it. *)
