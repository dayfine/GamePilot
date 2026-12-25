(** The live {!Fossil_revival.game_steps} and the ["revive_fossil"] game action.

    GamePilot's own. PokemonSimulation's FRLG maps leave the experiment room
    out, so its walks are counted room legs ({!Room_legs}) laid on pret's layout
    (pokefirered [data/layouts/CinnabarIsland_PokemonLab_ExperimentRoom]). *)

val to_doctor_legs : Room_legs.leg list
(** From the mat (7, 9): east 3, north 6, east 1 to (11, 3), west of the desk,
    facing it (or, with the doctor at (11, 3), a tap that bumps him from (10,
    3), facing him). *)

val doctor_side_legs : Room_legs.leg list list
(** The turns before each A for the doctor, from {!to_doctor_legs}' end: none
    (the player faces east already, so a tap would step), then north, then
    south. *)

val back_to_mat_legs : Room_legs.leg list
(** From row 3: west into the wall at (1, 3), south into the wall at (1, 9),
    east 6 onto the mat. *)

val door_legs : Room_legs.leg list
(** From the mat: south through the arrow mat's warp to the hall, which walks
    the player a tile south of its door (25, 5), and north back through it onto
    the mat. *)

val door_exit_ms : int
(** After the hall's fade: the game's own step south off its door before the
    D-pad is taken: 600 ms. *)

val doctor_answer_ms : int
(** How long the doctor's first page may take to show after the A: 1.5 s. *)

val pages_to_list : int
(** The doctor's pages that end on his arrow before his list: 3 ("Hiya!", "I am
    important doctor...", "Here, I study rare POKéMON fossils..."); the fourth,
    "Have you a fossil for me?", shows the list. *)

val list_wait_ms : int
(** After A on the third page, until the list takes the D-pad: 1.5 s, as the
    lift's menu. *)

val live_game_steps : log:(string -> unit) -> Fossil_revival.game_steps
(** The steps on the game: bag counts ({!Bag_items.count}), the room legs from
    the player on the mat facing north, A and the doctor's page
    ({!Frlg_readers.Dialog.dialog_up}), and the hand-over (his pages, the row,
    {!Menu_input.answer_yes}, the talk settle). *)

val handlers :
  log:(string -> unit) ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** [revive_fossil], args [{"species", "species_option"?}]: the gift as
    ["gift_rng"] reads it ({!Gift_targets.arg}), which must be a fossil
    ([bad_args] otherwise); {!Fossil_revival.run} with {!live_game_steps},
    failing as its {!Fossil_revival.failure_code}. *)
