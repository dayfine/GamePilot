(** Multi-console CLI flags for [gamepilot run]: [--consoles], [--mgba-ports],
    and repeatable [--slot-options], plus validation against a program's
    {!Program_registry.console_spec}. *)

(** How the user selected the consoles for a coordinated multi-slot job. *)
type selection =
  | None_given  (** Neither [--consoles] nor [--mgba-ports] was passed. *)
  | Consoles of string list
      (** Ordered console IDs from [--consoles a,b,...]. *)
  | Mgba_ports of int list
      (** Ordered mGBA TCP ports from [--mgba-ports p1,p2,...]. *)

type t = {
  selection : selection;  (** Selected consoles or mGBA ports, if any. *)
  slot_options : (string * (string * string) list) list;
      (** Per-slot option overrides from [--slot-options <slot>:<k=v,...>]. *)
}
(** Parsed multi-console CLI flags. *)

val empty : t
(** Empty multi-console flags (no selection and no slot options). *)

val parse : string list -> (t * string list, string) result
(** Extracts [--consoles], [--mgba-ports], and [--slot-options] from a
    [gamepilot run] flag list, returning the parsed multi-console flags and the
    remaining flags in their original order. *)

val validate :
  program:string -> Program_registry.console_spec -> t -> (unit, string) result
(** Validates [t] against a program's {!Program_registry.console_spec}: rejects
    multi-console flags on [Single] programs and checks console count bounds and
    slot names on [Multi] programs. *)
