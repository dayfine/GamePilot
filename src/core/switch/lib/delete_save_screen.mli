(** Reader: the screens of System Settings > Data Management > Delete Save Data
    on the full 1920x1080 frame (the daemon's [native] viewport).

    Detects the game's Delete Save Data page (distinguished from Manage
    Software), the Caution screen's red Delete Save Data button and selection
    state, and the "Successfully deleted save data." confirmation. The game is
    identified by matching its icon template. *)

type game = { key : string; icon : Effects.template_hash }
(** A game as the page reader knows it: a short key (its probe's id) and its
    uploaded icon template, in frame pixels. *)

val icon_probe : game -> Wire.probe_spec
(** The game's icon match on its page, on the [native] viewport: {!is_game}. *)

val colour_probes : Wire.probe_spec list
(** The colour probes the other readers need, on the [native] viewport. *)

val icon_id : string -> string
(** The icon probe's id for a game's key: [delete_save.icon.<key>]. *)

val max_icon_score : float
(** 0.02: the most a game's icon match scores on its own page. *)

val game_page : Effects.measurements -> bool
(** A game's "Delete Save Data for <user>" page, that row selected. *)

val is_game : string -> Effects.measurements -> bool
(** The page's icon is the game's with this key ({!max_icon_score}). *)

(** What the Caution screen's red Delete Save Data button shows. *)
type caution =
  | Red_selected  (** the red button, selected: A deletes *)
  | Red_not_selected  (** the red button, Cancel selected *)
  | No_red_button  (** not the Caution screen, or its button still greyed *)

val caution : Effects.measurements -> caution
(** The red button as the frame shows it: red inside, and whether the blue
    selection frame is round it. *)

val caution_to_string : caution -> string
(** A reading in words, for logs and tests ("the red button, selected"). *)

val deleted : Effects.measurements -> bool
(** "Successfully deleted save data." with its OK button selected. *)
