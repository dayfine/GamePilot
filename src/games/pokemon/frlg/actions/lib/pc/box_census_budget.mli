(** How many looks at the screen {!Box_census_steps} takes: at one thing before
    it gives up on it, and in all. *)

val max_summary_looks : int
(** At a summary page until its species reads twice alike: 12. *)

val max_return_looks : int
(** For the box screen after a summary: 20. *)

val max_survey_looks : int
(** At a box's grid until it reads twice alike: 6. *)

val max_menu_waits : int
(** For a Pokémon's menu to show after A: 20. *)

val max_off_box_looks : int
(** In a row, for the box screen to show while the hand walks: 20. *)

val max_looks : summaries:int -> int
(** The whole census with this many summaries opened: the opening's 240; for
    each box its grid, its moves and every slot twice; the box changes; and the
    looks of each summary and one more. *)
