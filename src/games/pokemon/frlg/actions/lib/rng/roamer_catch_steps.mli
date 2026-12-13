(** {!Roamer_catch.game_steps} on the game: the lead's summary
    ({!Party_summary}), the ball's row read by name ({!Bag_items}), the search
    of {!Roamer_search} with no Repel, Route 7's grass only while the AREA page
    puts the roamer there ({!Roamer_area}), and its intro's shiny check, the
    catch loop on {!Battle_catch_steps}, and the caught roamer's summary star.
*)

val make :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  fly_slot:int ->
  species:string ->
  Roamer_catch.game_steps
(** [fly_slot]: the member that flies to Celadon City; [species]: the roamer,
    whose shiny frame is kept under its name; [reset_mode]: where a caught shiny
    is left for a person ({!Rng_reset.hand_over}). *)
