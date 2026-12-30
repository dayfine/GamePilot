(** Pure move planner for the FRLG shiny living dex
    (docs/design/frlg/FRLG-Shiny-Living-Dex.md): plans empty-slot moves ([MOVE]
    then [PLACE], never [SHIFT]) to place national dex #1-#150 shinies into
    Boxes 8-12 and the 65 FRLG species past #151 into Boxes 5-7 (design section
    8), gather duplicates and non-shinies into holding Boxes 1-2, and keep Boxes
    13-14 clear for ACE. Party members, unread slots (0x0351, Bad Eggs), Box 3
    position 0, the ACE partner (non-shiny Mr. Mime) and an Unown in a letter's
    slot ({!Unown_slots}) are frozen. *)

type slot = {
  box : int;  (** Absolute box number (1..14). *)
  pos : int;  (** Row-major position within the box (0..29). *)
}
(** One PC box slot. *)

type move = { from : slot; to_ : slot; species : string }
(** One empty-target PC move. *)

val dex_boxes : int list
(** Boxes 8..12: national dex #1-#150 (30 slots per box; Mew #151 excluded). *)

val holding_boxes : int list
(** Boxes 1..2: duplicates and non-shinies (60 slots, no spill-over). *)

val intake_boxes : int list
(** Box 4: catch intake; with spare Box 3, the cycle-breaking scratch slots. *)

val later_boxes : int list
(** Boxes 5..7: the species past #151 ({!Living_dex_later}). *)

val reserved_boxes : int list
(** Boxes 13..14: reserved for ACE, never used as move targets. *)

val ace_slot : slot
(** Box 3 position 0: ACE's glitch Pokémon, never moved. *)

val dex_slot : int -> slot
(** Target {!slot} for national dex number [n] (1..150): Box [8 + (n-1)/30],
    position [(n-1) mod 30]. *)

val living_dex_slot : Frlg_text.Species_names.t -> string -> slot option
(** A species' living-dex slot: {!dex_slot} for #1-#150,
    {!Living_dex_later.slot} past #151, {!Unown_slots.slot} for a named letter
    ([unown-c]), [None] for Mew and species no FRLG save can hold. *)

val species_dex : Frlg_text.Species_names.t -> string -> int option
(** National dex number (1..150) for a species slug, or [None] for Mew (#151)
    and later generations. *)

val plan :
  species_order:Frlg_text.Species_names.t ->
  trades:(string * string) list ->
  Box_census_steps.entry list ->
  (move list, string * string) result
(** Plans the empty-target moves for all boxed Pokémon in the census; a shiny
    waiting in its trade evolution's slot ([trades]: [(from, into)]) stays.
    [Error ("no_room", _)] when Boxes 1-2 hold over 60 or Boxes 4 and 3 have no
    free slot to break a cycle. *)

val apply_moves :
  move list -> Box_census_steps.entry list -> Box_census_steps.entry list
(** Updates a census's entries after a saved batch of moves (moving each entry's
    [box] and [position] without re-walking the PC). *)

val intake_box : Box_census_steps.entry list -> int option
(** {!intake_boxes} (Box 4) when it has an empty slot, or [None] when it is
    full. *)

val move_to_json : move -> Yojson.Safe.t
(** Encodes one move as [{"from":[box,pos],"to":[box,pos],"species":...}]. *)

val move_of_json : where:string -> Yojson.Safe.t -> (move, string) result
(** Decodes one move from JSON. *)
