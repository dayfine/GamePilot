(** The roamer's route, read off its Pokédex AREA page
    ({!Frlg_readers.Pokedex_area}): the Pokédex opened from the Start menu on
    NUMERICAL MODE: NATIONAL, the arrow moved to the roamer's number, its entry
    page then its AREA page opened with A, read, and closed back page by page to
    the overworld. Opening a menu moves no roamer (pokefirered's return to the
    field loads no map). New: the fork never reads the Pokédex. *)

val page_ms : int
(** Between the A that opens the entry page and the A that opens AREA, and
    between the Bs back: 1 s. *)

val read_timeout_ms : int
(** How long the marker may take to read the same twice: 3 s. *)

val route :
  log:(string -> unit) ->
  string ->
  (int option, Pokemon_engine.Failure.cause) result
(** The roamer's route (1 to 25) by the species' slug; [Ok None] when the page
    marks no single route or did not read. From and back to the overworld; on
    [Error] ([pokedex_not_closed], or [roamer_area_unread] for no species' slug)
    the Pokédex may still be open: do not walk. *)

val or_back_out :
  log:(string -> unit) ->
  ((int option, string) result, Pokemon_engine.Failure.cause) result ->
  (int option, Pokemon_engine.Failure.cause) result
(** {!route}'s answer from the read's: the outer [Error] a step that failed with
    the Pokédex open, the inner one a page that did not read, closed again. *)
