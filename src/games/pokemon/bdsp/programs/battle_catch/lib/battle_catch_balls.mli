(** The balls of [bdsp.battle_catch]'s options: [ball]'s and [fallback_ball]'s
    keys, the name each stands for, and the fallback ball's turn and carousel
    steps. Split from {!Battle_catch_options} to keep that decoder within the
    file-length limit. *)

val display_name : string -> (string, string) result
(** The Bag's name for a ball key: ["poke"] is the Poké Ball, any other key the
    capitalised word's Ball (["luxury"] the Luxury Ball); an unknown key is an
    error. *)

val parse_fallback :
  Run_options.t -> ((int * string) option * int, string) result
(** [fallback_ball] with its [fallback_turn], [None] for ["none"], and
    [fallback_ball_steps]. *)
