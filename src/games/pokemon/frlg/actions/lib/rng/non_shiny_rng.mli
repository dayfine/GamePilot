(** Non-shiny fallback for ["wild_rng"] and ["gift_rng"] when
    [--options shiny=false] is set: skips RNG resets, trainer IDs, seed tables
    and shiny checks, running a regular wild {!Capture} (pacing or casting the
    registered rod) or direct Game Corner prize claim instead. *)

val is_shiny : Run_options.t -> bool
(** [false] when [--options shiny=false] is set, [true] otherwise. *)

val decode_wild :
  ?options:Run_options.t ->
  Json_field.obj ->
  ( Wild_rng_plan.encounter_method * Capture_plan.t,
    Pokemon_engine.Failure.cause )
  result
(** Decodes a ["wild_rng"] action for non-shiny capture ([species], optional
    [ball], [balls], [encounters], [pace], [method] and [location], whose Safari
    Zone areas are {!Wild_encounter_method.at_location}'s), without requiring
    [tid], [sid] or RNG parameters. *)

val run_wild :
  Checkpoint_state.t ->
  encounter_method:Wild_rng_plan.encounter_method ->
  Capture_plan.t ->
  unit ->
  unit
(** Runs a non-shiny wild encounter and catch via {!Capture.run}, casting the
    registered rod for [Good_rod] / [Super_rod] or pacing otherwise; a Safari
    Zone target enters the zone and catches with its turns
    ({!Safari_wild_catch}). *)

val run_gift :
  Checkpoint_state.t ->
  species:string ->
  dialog:Gift_dialog.t ->
  prize_row:int ->
  unit ->
  unit
(** Claims a Game Corner prize directly via {!Game_corner.redeem_prize_mon}
    without RNG soft-reset or shiny check, once {!Game_corner.check_prize_coins}
    has found the coins to pay for it. *)
