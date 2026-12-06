(** Claims the Pokédex's rewards in every book (Scarlet and Violet, no fork
    counterpart: the fork has no Pokédex rewards program). From the overworld:
    Minus opens the Pokédex on its home, whose caught and battled counts and
    shelf of books (two or three) are logged; A opens the first book. In each
    book, when the trophy's red dot shows, X opens the rewards panel and every
    reward's message is pressed through with A, one A per message read finished
    (Violet's text speed is Slow, so nothing is pressed on a count), keeping
    each message's frame; the panel is done when no message shows and the dot is
    gone for a quiet while. B goes back to the book, R to the next. The run
    stops when R comes back to the first book, told by reading it (its counts
    and title), never by a count of books; then B leaves to the overworld.

    Every press waits for the screen it is meant for: a screen none of these
    reads gets no A, and the run fails when it stays. *)

type screen = {
  dex : Sv_readers.Pokedex_screen.t;  (** {!Sv_readers.Pokedex_screen.read} *)
  dialog : Sv_readers.Dialog_box.t;  (** {!Sv_readers.Dialog_box.read} *)
  overworld : bool;  (** {!Sv_readers.Overworld.shown} *)
}
(** What the claim reads. *)

val nothing : screen
(** No screen read: no frame. *)

type game_steps = {
  read_screen : unit -> screen;
  submit : Sv_actions.Story_input.submit;
  now : unit -> float;  (** The daemon's clock, ms. *)
  keep_frame : string -> unit;
      (** Keep the current frame in the run folder under this name. *)
  log : string -> unit;
}
(** What the claim reads and does in the game. *)

type book_claim = {
  counts : Sv_readers.Pokedex_screen.counts;  (** the book's counts *)
  messages : int;  (** reward messages pressed through; 0 with no dot *)
}
(** One book's claim. *)

val run : game_steps -> (book_claim list, Engine_run.Failure.cause) result
(** Claim every book's rewards from the overworld and come back to it; the books
    in the order R visited them. [dex_rewards_failed] when a screen it waits for
    does not come, the dot stays with no message, or more than 12 books go by
    without the first coming back. *)
