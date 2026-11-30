(** Turning the battle's X-button ball carousel to a ball by reading it
    ({!Bdsp_readers.Ball_carousel}), never by counting presses alone.

    After the fork's [move_to_ball] in
    PokemonBDSP/Programs/PokemonBDSP_BasicCatcher.cpp, which reads, presses,
    reads (with PokemonBDSP_BattleBallReader.cpp): a fast pass Right (240 ms a
    press, up to 50) then a slow pass Left (1 s a press, up to 5) for an
    overshoot, giving up when the first ball has been read three more times, and
    it reads the count, a count of 0 counted as unreadable. Here instead: the
    counted guess ([ball_row]) pressed first, either way, then single presses
    the same way, each read once settled; the search ends after one lap, when
    any ball is read a second time; the count is not read (a ball the Bag has
    none of is not shown). The carousel shows one ball of the Bag at a time and
    wraps at its ends (console A, 2026-11-30: ten Rights from the Poké Ball came
    back to it), and it opens on the ball last thrown. The carousel is read
    first: when it shows the ball wanted, nothing is pressed. Else the given
    guess is pressed (the [ball_row] or [fallback_ball_steps] option, negative
    Left), and from there one press at a time the same way, reading after each,
    until the wanted ball shows. A ball read a second time after the guess means
    a full lap without the wanted one: the ball is not in the Bag, and nothing
    is thrown. A ball with no template (the Master Ball) reads as unknown, so it
    is never taken for the wanted one. *)

(** A press on the carousel. *)
type direction =
  | Left  (** Toward the Bag's first ball. *)
  | Right  (** Toward its last. *)

type game_steps = {
  read_ball : unit -> Bdsp_readers.Ball_carousel.view option;
      (** The carousel after the last press settled; [None] when it does not
          show. *)
  press : direction -> unit;  (** One press. *)
  log : string -> unit;  (** A line for the run's log. *)
}
(** What turning the carousel reads and presses. *)

val max_presses : int
(** 24: single presses after the guess before giving up when no ball is read
    twice (a carousel of balls with no template), more than the 17 kinds of ball
    BDSP's Bag holds. *)

val select : game_steps -> name:string -> guess:int -> (unit, string) result
(** Turns the carousel until it shows the named ball, [guess] the presses to try
    first (negative Left, 0 none); an error (the catch pauses, nothing thrown)
    when the carousel does not show or the ball is not found within a lap. *)

val templates :
  (string * string) list ->
  wanted:string ->
  ((string * Effects.template_hash) list, string) result
(** Every ball's icon template uploaded, from each ball's name and its PNG's
    bytes ({!Bdsp_readers.Ball_carousel.icon_asset}): the carousel is read for
    whichever ball it shows, not only the one wanted. An error (nothing pressed,
    nothing thrown) when the [wanted] ball has no template, as the Master Ball
    has none yet. Uploading the same bytes again sends nothing. *)

val guess : last_ball:string option -> first:int -> switch:int -> string -> int
(** The presses to try first for the named ball: [first] ([ball_row]) for the
    battle's first throw, [switch] ([fallback_ball_steps]) after a throw of
    another ball, none after one of this ball (the carousel opens on the ball
    last thrown). *)

val turn_to :
  picture:Wire.box ->
  log:(string -> unit) ->
  icons:(string * string) list ->
  tap:(Wire.button -> unit) ->
  settle_ms:int ->
  nav:(Wire.button -> int -> unit) ->
  last_ball:string option ->
  first:int ->
  switch:int ->
  string ->
  (unit, string) result
(** Opens the carousel (X by [tap], then [settle_ms]) and turns it to the named
    ball ({!select} from its {!guess}, by [nav] presses of Left or Right, one at
    a time once past the guess, read with {!live_game_steps}), the balls'
    [icons] as for {!templates}; an error when the ball has no template (before
    X) or is not found, the carousel's probes then logged
    ({!Bdsp_readers.Ball_carousel.describe}). *)

val live_game_steps :
  press:(direction -> unit) -> log:(string -> unit) -> string list -> game_steps
(** Live steps reading the named balls' icons: [read_ball] waits for the
    carousel (3 s at most) and takes it once two reads 250 ms apart agree, so a
    ball sliding in is not taken for the one shown. Subscribe
    {!Bdsp_readers.Ball_carousel.probes} for those balls around their use. *)
