(** Reader: the game's main menu (X): its entries on the left ("Boxes",
    "Satchel", "Pokédex", "Mable's Research"...) and the party on the right.
    Ported from PokemonLZA_MainMenuDetector.cpp: {!Button_detector} matches of
    the right arrow and of the B button (the "B Close" at the bottom right),
    both showing. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The two probes, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** Both buttons show; [false] when a probe is missing. *)

type buttons = {
  right_arrow : bool;  (** The right arrow in the menu's box shows. *)
  b_button : bool;  (** The "B Close" prompt at the bottom right shows. *)
}
(** Whether each of the main menu's two indicator buttons shows. *)

val buttons : Effects.measurements -> buttons
(** Whether the right arrow and the B button each show. *)
