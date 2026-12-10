(** What the dex box planner prints: a plan, an audit of missing targets, and a
    plan with a batch's check, each as one JSON object
    (docs/roadmap/home-swsh-sv-dex-boxes.md shows how they are used). *)

val plan :
  Home_dex_plan.Dex_layout.selection ->
  Home_dex_plan.Spare_moves.t ->
  Home_dex_plan.Batch_route.t ->
  Yojson.Safe.t
(** The milestone and its boxes, the odd box ranges its games sync straight from
    the living dex, counts of filled and unread targets, the moves, their route
    in batches with its estimate, the blocked targets and the Pokémon in the
    milestone's boxes off any target. *)

val checked_plan :
  Home_dex_plan.Dex_layout.selection ->
  Home_dex_plan.Spare_moves.t ->
  Home_dex_plan.Batch_route.t ->
  batch_number:int ->
  Home_dex_plan.Batch_route.batch ->
  Home_dex_plan.Batch_check.failure list ->
  Yojson.Safe.t
(** {!plan} with a ["verification"] field added: whether batch [batch_number]
    passed, how many moves it checked, and each failure. *)

val missing :
  Home_dex_plan.Dex_layout.selection ->
  Home_dex_plan.Missing_targets.missing list ->
  Yojson.Safe.t
(** The milestone, its target count, the odd box ranges and its missing targets,
    each with what is in its slot. *)
