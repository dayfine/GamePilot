(** Reader: the Pokédex (opened with Minus) on its three screens the rewards are
    claimed from (console A, 2026-12-05, 1080p, Scarlet in Traditional Chinese
    and Violet in English): its home (the books on a shelf beside the caught and
    battled counts), a book (its entries as spines under a navy bar with the
    book's counts and title) and a book's rewards panel (X: a navy panel over
    the lower half, the rewards on a line).

    Language-independent: colours, and the counts' digits by their shapes
    ({!Digit_shapes}); the book's title is not read as text, only as how much of
    its strip is white, to tell two books apart.

    Every Pokédex screen has a white header bar (x 700 to 900, y 125 to 140:
    (250, 253, 252), stddevs summing to 4; read as every channel 205 up and
    stddevs summing to 20 at most). The book's bar (x 640 to 800, y 225 to 250,
    between the battled count and the title) and the panel (x 700 to 1000, y 480
    to 520) are navy, (32, 48, 67) and (26, 48, 70) with stddevs summing to 3 at
    most; read as red 50 at most, green 35 to 65, blue 52 to 85, stddevs summing
    to 12 at most. Elsewhere on these screens they are wood or spines (stddevs
    40 up); on a Pokédex entry they are (26, 55, 88) or bluer, never met where
    these screens are read.

    The trophy (X) has a red dot while rewards wait: x 271 to 287, y 813 to 829
    on the book, y 343 to 359 on the panel; 71% of the box red (red 190 up,
    green and blue 120 at most) when it shows, none when not; read as 35%. On
    the panel the dot stays while the rewards' messages show and goes with the
    last (Scarlet's Paldea book: 20 frames with it, then none).

    The home is told by its caught count's dark pill, left of the number (x 1180
    to 1210, y 345 to 355: (116, 94, 78), stddevs summing to 22; read as red 90
    to 145, green 70 to 120, blue 58 to 100, stddevs summing to 45 at most),
    where the book shows spines (stddevs 100 up) and the panel wood (blue 50 at
    most).

    The counts: on the home, right-aligned in two dark pills (caught x 1185 to
    1287, y 352 to 390; battled 70 lower); on the book, left-aligned in its bar
    (caught x 312 to 410, battled x 492 to 600, y 222 to 260). *)

type counts = {
  caught : int option;  (** Pokémon caught, [None] when unread *)
  battled : int option;  (** Pokémon battled (seen), [None] when unread *)
}
(** A Pokédex's two counts. *)

type book = {
  counts : counts;  (** the book's own counts, in its bar *)
  title_ink : float;
      (** the share of the title strip (x 760 to 1170, y 225 to 258) that is
          white (each channel 190 up): 0.112 for Scarlet's Paldea book and 0.078
          for its Kitakami, 0.090 and 0.176 on Violet *)
  rewards_waiting : bool;  (** the trophy's red dot shows *)
}
(** An open book, as read on its spines' screen. *)

(** Which Pokédex screen shows. *)
type t =
  | Not_shown  (** none of the three, or one not yet settled *)
  | Home of counts  (** the home, with its counts *)
  | Book of book  (** a book's spines *)
  | Rewards of { rewards_waiting : bool }
      (** a book's rewards panel; [rewards_waiting], the trophy's red dot *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The header, bar and panel colours, the two dots and the title's white, and
    the four counts' grey pixels. *)

val read : Effects.measurements -> t
(** The screen: [Book] when the header and the bar read, [Rewards] when the
    header and the panel read but not the bar, [Home] when the header and the
    pill read; else [Not_shown]. *)

val same_book : book -> book -> bool
(** The same book read twice: equal counts and title shares within 0.01. Two
    books told apart only by their counts and title shares within 0.01 would
    read the same. *)

val counts_to_string : counts -> string
(** ["238 caught, 242 battled"], ["?"] for a count that did not read. *)
