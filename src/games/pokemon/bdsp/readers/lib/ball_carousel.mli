(** Reader: which Poké Ball the battle's X-button ball carousel shows.

    Ported in purpose from [PokemonBDSP_BattleBallReader.cpp] and
    [PokemonBDSP_PokeballSpriteMatcher.cpp]. Where we differ: we detect the
    carousel via two colour strips and match icons with language-independent
    BDSP templates (no name or count OCR); balls without a template read as
    {!Unknown_ball}. *)

val icon_assets : (string * string) list
(** Each ball with an icon template and the template's repo path: Poké, Premier,
    Great, Dusk, Quick, Dive, Nest, Net, Ultra and Luxury Ball. No Master or
    Timer Ball template. *)

val icon_asset : string -> string option
(** The repo path of the named ball's icon template ("Ultra Ball"); [None] for a
    ball with no template. *)

val probes :
  picture:Wire.box ->
  icons:(string * Effects.template_hash) list ->
  Wire.probe_spec list
(** The carousel's two strips and, for each named ball, its icon's probe (the
    icon uploaded as {!icon_asset}'s file), relative to [picture]. *)

(** The ball the carousel shows. *)
type view =
  | Ball of string  (** A ball named in the probes' [icons]. *)
  | Unknown_ball  (** A ball none of their templates matches. *)

val read : Effects.measurements -> string list -> view option
(** The carousel's ball among the named ones (those subscribed); [None] when the
    carousel is not up. *)

val describe : Effects.measurements -> string list -> string
(** The strips' shares and the named balls' icon scores, for a log line. *)
