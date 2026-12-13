(** Whether the Pokédex has a species seen or caught, read off its numerical
    list: the Pokédex opened from the Start menu, NUMERICAL MODE, the list's
    arrow moved to the species' number, its row read, the Pokédex closed. New:
    the fork reads no Pokédex list. {!Pokedex_entry_steps} are the game's steps.
    Kanto numbers only (1 to 151): NUMERICAL MODE is the Kanto list's on a save
    with the National Pokédex too. English only: rows are matched against the
    English names ({!Frlg_text.Species_names}). *)

(** What the Pokédex list shows for a species. *)
type entry =
  | Not_seen  (** dashes on its row, or its number past the list's end *)
  | Seen  (** seen, not caught *)
  | Caught  (** seen and caught: the Poké Ball on its row *)

val entry_name : entry -> string
(** ["not seen"], ["seen"], ["caught"]. *)

type shown = { row : int; number : int }
(** The list's arrow: its shown row (0..8) and the number on that row. *)

type game_steps = {
  open_list : unit -> unit;
      (** From the overworld: the Pokédex opened and its numerical list shown.
      *)
  look : unit -> shown option;
      (** The arrow and its number; [None] when they do not read. *)
  tap : Wire.button -> unit;  (** One D-pad tap on the list. *)
  hold_right : ms:int -> unit;
      (** RIGHT held [ms]: the read's first move when {!hold_for} gives one. *)
  entry_on : row:int -> name:string -> entry option;
      (** The shown row's entry for the species of this name: its name or the
          dashes, and the caught mark; [None] when the row shows neither. *)
  close_list : unit -> unit;  (** Back to the overworld. *)
  log : string -> unit;  (** Where {!read_with} logs the read. *)
}
(** What {!read_with} reads and does in the game. *)

val kanto_count : int
(** 151. *)

val hold_ms : pages:int -> int
(** How long RIGHT is held to page [pages] times, from holds measured on console
    B: about 0.9 s for the first pages, then 5.67 a second. *)

val hold_for : gap:int -> int option
(** The hold for a number [gap] rows below the arrow: {!hold_ms} of two pages
    fewer than the gap holds, so the taps finish going forward; [None] under 12
    pages, below the holds measured. *)

val max_taps : int
(** Taps at most before the read gives up: 60 (No001 to No243 takes 33). *)

val max_still : int
(** Taps in a row that move nothing, with the target below, before the list is
    taken to end above it: 2. *)

val number_of : Frlg_text.Species_names.t -> string -> int option
(** The species' Kanto number, by its slug (["magikarp"] is 129); [None] for an
    unknown slug or one past Mew. *)

val national_number_of : Frlg_text.Species_names.t -> string -> int option
(** The species' National Pokédex number, by its slug (["raikou"] is 243). *)

val seek_number : game_steps -> number:int -> (int option, string) result
(** On the list, the arrow moved to [number]: [Ok (Some row)] once on it,
    [Ok None] when the list ends above it. *)

val read_with :
  game_steps -> number:int -> name:string -> (entry, string) result
(** Opens the list, moves the arrow to [number], reads its row for [name] and
    closes the list (also after an [Error]). Logs
    ["Pokedex: MAGIKARP (No129) seen."]. *)
