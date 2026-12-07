(** The button detector the PLZA readers share, ported from
    PokemonLZA_ButtonDetector.cpp: a [core.find@1] probe for one button's
    template over a box, and whether a blob there matches it, with the fork's
    colour ranges, least sizes and score limits per button, scaled from 4K to
    1080p.

    Where it differs: the fork's detector also keeps where the button was; this
    says only whether it shows. Only the buttons the readers use are here. *)

(** The buttons the PLZA readers look for, each with its own template and size
    limits. *)
type button =
  | A  (** a prompt's A ("A Talk") *)
  | B  (** the main menu's B (Close) *)
  | Minus  (** the Run prompt's minus *)
  | Right  (** the main menu's right arrow *)
  | Dpad_up  (** the party bar's D-pad up marker *)
  | Dpad_down  (** the party bar's D-pad down marker *)
  | Dpad_up_interior  (** the D-pad up marker's black inside *)
  | Dpad_down_interior  (** the D-pad down marker's black inside *)

val probe :
  picture:Wire.box ->
  assets:Blob_assets.t ->
  id:string ->
  button ->
  Switch.Native_box.t ->
  Wire.probe_spec list
(** The probe named [id] for [button] over the box, for a game picture at
    [picture] in the frame. *)

val shown : Effects.measurements -> string -> button -> bool
(** A blob of the probe [id] matches [button]; [false] when the probe is
    missing. *)
