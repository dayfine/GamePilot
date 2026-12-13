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
    marks none or no single route. From and back to the overworld. [Error] as
    [roamer_area_unread] when the list or its row did not read, or as the step's
    cause. *)
