(** When a warp's, door's or closed menu's fade-in is over: the room stands
    still in full light, so the player takes input. The fade probe
    ({!Frlg_readers.Screen_facts.fade_id}) reads "no fade" too early, from the
    first lit frame.

    Where we differ: the fork waits a fixed 300 ms after the black ends
    (Overworld/PokemonFRLG_OverworldWalk.cpp), which the dim spell some warps
    show first (about 35 frames) outlasts; here the screen must change, then
    stand still. *)

type t
(** A watcher, from the first lit frame on. *)

val step_min : float
(** 10: a change in the fade probe's channel sum at least this large is a step
    of the fade-in. *)

val still_tolerance : float
(** 4: the screen stands still while its channel sum stays within this of where
    the still spell began (an NPC walking, water shimmering). *)

val still_ms : float
(** 200 ms: still this long after a change ends the fade-in. The game steps a
    warp's fade-in every 2 frames, or every 4 with the door's delayed fade
    (pret's [WarpFadeInScreenWithDelay]): a still spell between steps is
    shorter. *)

val unchanged_ms : float
(** 1000 ms: a screen that never changed from the first lit frame is up after
    this, longer than the dim spell (35 frames, 586 ms). *)

val create : Effects.measurements -> t
(** A watcher whose first lit frame is this one. *)

val seen : t -> Effects.measurements -> bool
(** Feeds the watcher one later frame: whether the fade-in is over by it. Frames
    go in order; one without the fade probe is skipped. *)

type watch
(** Every frame of a span, through any number of fades: whether one is still to
    finish its fade-in. A menu that closes to the overworld fades back in
    through the same dim spell as a warp. *)

val watch : unit -> watch
(** A watch that has seen no fade. *)

val watch_frame : watch -> Effects.measurements -> unit
(** Feeds the watch one frame, in order: a fade ({!Screen_state.Fade}) starts it
    over; its first lit frame starts a watcher ({!create}), which every later
    frame feeds ({!seen}) until it is over. *)

val fading : watch -> bool
(** A fade showed and its fade-in is not over yet. *)

val came_up : watch -> bool
(** A fade showed and its fade-in is over, with no fade since. *)
