(** A Day Care egg search kept to one seed: a plan's ["held_seed"] or
    ["pickup_seed"] (hex), when a save already holds the held frame or a pickup
    seed is calibrated. GamePilot's own. *)

val decode_both :
  where:string -> Json_field.obj -> (int option * int option, string) result
(** ["held_seed"] and ["pickup_seed"], each a 16-bit hex seed or unset. *)

val range :
  seeds:int array ->
  int option ->
  int * int ->
  (Frlg_rng.Egg_search.range, string) result
(** The search range over [seeds] in [[min, max]] advances: the pinned seed
    alone, or every seed when none is pinned; an error when the pin is not in
    [seeds]. *)
