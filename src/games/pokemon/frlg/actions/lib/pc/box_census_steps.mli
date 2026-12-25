(** What a box census presses on each screen it reads, from the overworld facing
    a Pokémon Center's PC to the overworld again, having read every Pokémon of
    all 14 boxes, moving nothing. Pure. New: the fork has no census. It goes in
    by MOVE POKéMON, which a full party does not close, and fails with the
    screen it sees when the box screen stays away for 20 looks. On each box it
    reads which slots hold a Pokémon ({!Frlg_readers.Pc_box_occupancy}) and
    visits only those ({!Box_census_route}), reading PKMN DATA there and the
    summary of a checked species or an egg; a box with none is left at once. *)

type summary = {
  species : string option;  (** The info page's species, when read. *)
  level : int option;  (** The page's level, when read. *)
  shiny : bool;  (** {!Frlg_readers.Shiny_star.shiny}. *)
}
(** A summary page on screen. *)

type menu = Box_census_menu.t = {
  row : int;  (** From 0, MOVE. *)
  label : string option;  (** The row's text, when read. *)
}
(** A box Pokémon's menu under MOVE POKéMON, by its arrow. *)

type look = {
  box : Pc_box_walk.look;  (** The PC's screens, as the withdraw reads. *)
  grid : bool list option;
      (** On a box screen, the 30 slots that hold a Pokémon, row-major
          ({!Frlg_readers.Pc_box_occupancy.occupied}). *)
  menu : menu option;  (** {!Frlg_readers.Pc_move_menu}. *)
  summary : summary option;  (** [Some] while a summary page shows. *)
}
(** One frame: the PC's screens, or a summary page over them. *)

type entry = {
  box : int;
      (** Absolute box (1..14) once resolved by {!Box_numbering}, or relative
          walked box (0..13) while walking; [-1] the party ({!Box_census}). *)
  walked : int;
      (** Relative to the walk: 0 the box the PC opened on, 1 the one after it,
          ...; [-1] the party. *)
  slot : int;  (** The slot in the walk's order (0..29; party 0..5). *)
  position : int;
      (** Row-major position in the box (0..29, {!Pc_box_walk.slot_position};
          party 0..5). *)
  species : string option;
      (** The summary's species where one was opened, else PKMN DATA's; [None]
          when neither read. *)
  level : int option;  (** The summary's level; [None] as [shiny], or unread. *)
  shiny : bool option;  (** [None] where no summary was opened. *)
}
(** One occupied slot. *)

type t
(** Where the census is, and the slots read so far. *)

val total_boxes : int
(** 14. *)

val max_looks : t -> int
(** The looks {!next} may take so far: the opening's 240; for each box 6 at its
    grid, 35 moves and every slot twice; 60 for each box change; and 57 for each
    summary opened and one more, so a census that opens every slot's summary has
    its budget. *)

val box : t -> int option
(** The box being walked (as an {!entry}'s [box]), once its grid has been read
    once. *)

val surveying : t -> bool
(** Reading a box's grid. *)

val start : check:(string -> bool) -> t
(** At the PC, nothing pressed; a slot whose species [check] holds gets its
    summary read. *)

val next : t -> look -> t * Pc_deposit_steps.press
(** The press for this look, and where the census is once it went in. *)

val entries : t -> entry list
(** The occupied slots read so far, in the walk's order. *)
