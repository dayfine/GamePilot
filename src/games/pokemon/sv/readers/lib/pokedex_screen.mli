(** Reader: the Pokédex (opened with Minus) on its three screens the rewards are
    claimed from (1080p): its home (the books on a shelf beside the caught and
    battled counts), a book (its entries as spines under a navy bar with the
    book's counts and title) and a book's rewards panel (X: a navy panel over
    the lower half, the rewards on a line).

    Language-independent: colours, and the counts' digits by their shapes
    ({!Digit_shapes}); the book's title is not read as text, only as how much of
    its strip is white, to tell two books apart.

    Every Pokédex screen has a white header bar. The book's bar and the panel
    are a flat navy (about (30, 48, 68)); elsewhere on these screens those boxes
    show wood or spines (stddevs 40 up), and a Pokédex entry's bluer navy is
    never met where these screens are read.

    The trophy (X) has a red dot while rewards wait, read as 35% of its box red
    (71% when it shows, none when not). On the panel the dot stays while the
    rewards' messages show and goes with the last.

    The home is told by its caught count's dark pill, left of the number, where
    the book shows spines and the panel wood. The pills sit right of the shelf's
    last book, so they move with the number of books: two (Paldea and Kitakami)
    or three (Blueberry too), 224 px further right. A one-book shelf (no DLC) is
    not read.

    The counts: on the home, right-aligned in two dark pills; on the book,
    left-aligned in its bar. *)

type counts = {
  caught : int option;  (** Pokémon caught, [None] when unread *)
  battled : int option;  (** Pokémon battled (seen), [None] when unread *)
}
(** A Pokédex's two counts. *)

type book = {
  counts : counts;  (** the book's own counts, in its bar *)
  title_ink : float;
      (** the share of the title strip (x 760 to 1170, y 225 to 258) that is
          white (each channel 190 up), a book's own: 0.08 to 0.18 *)
  rewards_waiting : bool;  (** the trophy's red dot shows *)
}
(** An open book, as read on its spines' screen. *)

(** Which Pokédex screen shows. *)
type t =
  | Not_shown  (** none of the three, or one not yet settled *)
  | Home of { counts : counts; books : int }
      (** the home, with its counts and how many books its shelf holds (2 or 3)
      *)
  | Book of book  (** a book's spines *)
  | Rewards of { rewards_waiting : bool }
      (** a book's rewards panel; [rewards_waiting], the trophy's red dot *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The header, bar and panel colours, the home's pill for each shelf, the two
    dots and the title's white, and the counts' grey pixels (the book's, and the
    home's for each shelf). *)

val read : Effects.measurements -> t
(** The screen: [Book] when the header and the bar read, [Rewards] when the
    header and the panel read but not the bar, [Home] when the header and a
    shelf's pill read (three books tried first); else [Not_shown]. *)

val same_book : book -> book -> bool
(** The same book read twice: equal counts and title shares within 0.01. Two
    books told apart only by their counts and title shares within 0.01 would
    read the same. *)

val counts_to_string : counts -> string
(** ["238 caught, 242 battled"], ["?"] for a count that did not read. *)
