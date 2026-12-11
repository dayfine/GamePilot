(** PLZA's Mystery Gift catalog: the gifts [plza.claim-gifts] claims and
    [pokemon_home.bank-plza] banks in Pokémon HOME, as [gifts.json] beside this
    library lists them ({!Gift_catalog_decode} reads it): the one place each
    gift's HOME boxes are written, while Box 1 slots are derived from the live
    gifts in claim order ({!assign_slots}). Pure: the gifts, the date a run
    compares their expiry with, and the lines that print them. Ours: the fork
    has no Mystery Gift program. *)

type date = { year : int; month : int; day : int }
(** A calendar day, as ISO writes it ([YYYY-MM-DD]). *)

val date_of_string : string -> (date, string) result
(** ["YYYY-MM-DD"], a real day (30 February is refused). *)

val date_to_string : date -> string
(** Formats as ["YYYY-MM-DD"]. *)

val compare_date : date -> date -> int
(** Earlier days first. *)

(** How a gift is claimed from the game's Mystery Gift menu. *)
type how =
  | Code  (** typed on "Get with Code/Password" *)
  | Internet  (** picked from the "Get via Internet" list *)
  | Home  (** received through Pokémon HOME, which the program cannot do yet *)

val how_name : how -> string
(** ["code"], ["internet"], ["home"]: as [gifts.json] writes it. *)

type box_slot = { box : int; slot : int }
(** A Boxes slot: box 1 the first, slot 1 to 30 left to right, then down. *)

type pokemon = {
  home_boxes : int list;
      (** The Pokémon HOME boxes it is banked in later (pokemon_home.bank-plza),
          tried in order: the first with an empty slot takes it. *)
  home_scan_from : int option;
      (** Optional HOME box number to start scanning from (up to 300) for the
          first empty or same-species-only box when [home_boxes] are full or
          empty. *)
  home_order : Pokemon_home.Box_view.order;
      (** How each of them is searched for its first empty slot: bank-home's
          scan order, so the catalog names the reader's type, not a copy. *)
}
(** Where a gift's Pokémon goes. *)

type gift = {
  id : string;  (** Short, lower case and [-]: ["xerneas-30th"]. *)
  name : string;  (** As a player calls it: ["Shiny Xerneas"]. *)
  how : how;
  code : string option;  (** The code, for a {!Code} gift only. *)
  expires : date;  (** The last day it can be claimed. *)
  pokemon : pokemon option;  (** [None]: items, nothing lands in a box. *)
  source : string;
      (** The page that announced it (Dittobase, Nintendo Life or VGC). *)
}
(** One gift. *)

type t = gift list
(** The gifts, in the order a run claims them. *)

val expired : today:date -> gift -> bool
(** Its last day is before [today]: claim-gifts does not try it, and bank-home
    does not move its Pokémon. *)

val skipped_line : gift -> string
(** The log line of a gift {!expired} skips:
    ["Skipping <id>: its last day was YYYY-MM-DD."] *)

val line : gift -> string
(** The gift for the run's log: id, name, how and last day. *)

val lines : t -> string list
(** {!line} of each gift. *)

val assign_slots : gift list -> (gift * box_slot) list
(** Box 1 slots for an ordered list of Pokémon gifts (in claim order) on a save
    with five Pokémon in the party and Box 1 empty: the 2nd through [n]th gifts
    land in Box 1 slots [1] to [n - 1], and the 1st lands in party slot 6 and is
    moved into Box 1 slot [n]. Preserves the input list's order. *)

val guide_table : t -> string
(** The catalog as the guide's [gifts] block shows it: a Markdown table of name,
    how, code, last day, box and HOME boxes. *)
