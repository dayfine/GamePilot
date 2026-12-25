(** The plan's [talk_check] game action: talk to the person faced and pass only
    if a page of their words shows one of the plan's expected lines, so a story
    talk proves the game's state (pokefirered picks an NPC's line from a scene
    variable or flag). Not in the fork. Lines are matched whole, as the game
    breaks them (pret's text up to a [\n], [\l] or [\p]), by
    {!Frlg_text.Dialog_lines}; the talk settle runs through the rest. *)

type page = Frlg_text.Line_reading.reading list
(** A page's two lines, top first. *)

type game_steps = {
  press_a : unit -> unit;  (** talks, then turns a page *)
  read_page : unit -> page option;
      (** the box's page once printed; [None] when no box shows *)
  finish : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** the talk settle after an expected line *)
}
(** What the check reads and does in the game. *)

val max_pages : int
(** Pages read before giving up: 16. *)

val check :
  game_steps ->
  log:(string -> unit) ->
  expect:string list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Fails as [not_said] when the box closes, or {!max_pages} pass, with no page
    showing an expected line, naming the lines expected and each page's best
    score. *)

val await_said :
  log:(string -> unit) ->
  box_ms:int ->
  string list ->
  (unit, Pokemon_engine.Failure.cause) result
(** The same check on a box the game opens by itself, with no A to talk: waits
    up to [box_ms] for it, and closes it once an expected line showed. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [talk_check], args [{"expect": [<line>, ...]}], at least one line; a
    character the font lacks fails as [bad_args]. *)
