(** Reader: the move effectiveness symbols beside the four moves while ZL locks
    on in battle: the fork's move effectiveness symbol detector
    (PokemonLZA_MoveEffectivenessSymbol.cpp). In each move's box, white blobs
    scored against the four symbols' templates; the best score under 150 names
    the move's symbol. Each blob is scored with the pixels outside its range
    black ([masked]), as the fork's mask filter does. *)

(** A move's symbol, weakest first, as the fork orders them. *)
type symbol = No_effect | Not_very_effective | Effective | Super_effective

val symbol_name : symbol -> string
(** As the fork logs it: ["No Effect"], ["Not Very Effective"], ["Effective"],
    ["Super Effective"]. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The 16 probes (four boxes, four templates each). *)

val read : Effects.measurements -> symbol option list
(** The four moves' symbols, top, left, right, bottom; [None] for a move with
    none (or a missing probe). *)
