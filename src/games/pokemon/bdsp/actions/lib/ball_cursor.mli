(** Turning the battle's X-button ball carousel to a ball by reading it
    ({!Bdsp_readers.Ball_carousel}), never by counting presses alone.

    After [PokemonBDSP/Programs/PokemonBDSP_BasicCatcher.cpp] and
    [PokemonBDSP_BattleBallReader.cpp]. Where we differ: tries an initial
    counted guess first, then steps one press at a time, giving up after one
    full lap (any ball read twice) without reading counts; balls without a
    template read as unknown and are never mistaken for the wanted ball. *)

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
(** Uploads every ball's icon template PNG bytes
    ({!Bdsp_readers.Ball_carousel.icon_asset}) so any shown ball can be
    identified; returns [Error] if [wanted] has no template. *)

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
(** Opens the carousel with X and turns it to the named ball via {!select} and
    {!live_game_steps}. Returns [Error] if the ball has no template (before
    pressing X) or is not found, logging {!Bdsp_readers.Ball_carousel.describe}.
*)

val live_game_steps :
  press:(direction -> unit) -> log:(string -> unit) -> string list -> game_steps
(** Live steps reading the named balls' icons: waits for two agreeing reads so a
    sliding-in ball is not misread. Caller must subscribe
    {!Bdsp_readers.Ball_carousel.probes} around use. *)
