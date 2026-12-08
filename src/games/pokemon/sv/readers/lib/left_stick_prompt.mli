(** The L-stick glyph from PokemonSV_WhiteButtonDetector.cpp. The fork's
    template crop occupies the entire
    [Packages/Resources/PokemonSV/Buttons/LStick.png]. The runtime asset is a
    byte-for-byte copy. A caller supplies its bytes from [template_path] at the
    run boundary. *)

val template_path : string
(** The runtime copy of the Packages resource, relative to the data root. *)

type t
(** A detector in a chosen box on the native Switch viewport. *)

val make :
  backend:Wire.backend ->
  template:string ->
  id:string ->
  Wire.box ->
  (t, string) result
(** [template] is the uploaded PNG's hash. The detector converts capture pixels
    to the game pixels reported by the find probe. *)

val probe : t -> Wire.probe_spec
(** Subscribe while looking for the prompt. *)

(** What the watcher must see in measured frames. *)
type state =
  | Shown  (** A complete matching glyph in the search box. *)
  | Gone  (** The search found no matching glyph. *)

val watcher : t -> state -> Effects.measurements -> bool
(** Stateful watcher requiring a 250 ms continuous hold, as the fork's detector
    does. Missing measurements satisfy neither state; glyphs clipped on any of
    the four edges are rejected. *)
