(** Whether a leg is over: the screen has stood still since its hold ended, long
    enough that nothing its last step set off can still be coming. It ends the
    walk's watch after a leg ({!Grid_walker.Leg_walker.clear_late_interrupts})
    early, which otherwise waits its whole 3.5 s cap for a battle whose flash
    {!Battle_flash} missed.

    A wild battle's flash shows about 13 frames after the step that set it off,
    and its transition runs from there to the battle's screen; a message's box
    shows about 400 ms after the step. All of them move the screen's brightness.
    So the watch ends early only when the leg showed no dip at all (a frame
    below {!dip_share} of the brightest in the last {!Battle_flash.window_ms},
    in the hold or the watch), and the brightness then stood within
    {!still_change} for {!still_ms}. A dip too shallow for {!Battle_flash}
    (0.88) still keeps the whole watch, as before; so does a screen that never
    holds still (water, people walking by). A run in Mt. Ember on the Switch
    dipped to 0.96 at most, a message's box to 0.88. *)

type t
(** One leg's watcher: whether its frames dipped. *)

val dip_share : float
(** 0.93 *)

val still_change : float
(** 3.0: the most the fade box's brightness (the sum of its mean R, G and B)
    moves between still frames, as the settle's still read
    ([Frlg_actions.Scene_readings]). *)

val still_ms : int
(** 500: how long the screen stands still, from a watch's start. *)

val create : unit -> t
(** A watcher for one leg, its holds and its watches. *)

val see_hold : t -> Effects.measurements -> bool
(** Shows the watcher a hold's frame; true once the leg has dipped. *)

val hold_watcher : t -> Grid_walker.Watch_along.t
(** {!see_hold} along a hold. Not for a leg onto a warp: its fade is a dip, and
    the warp's own wait ({!Warp_wait}) comes before the watch. *)

val settled : t -> unit -> Effects.measurements -> bool
(** A fresh reader for one watch after the leg's hold: true once the screen has
    stood still for {!still_ms} since the watch began, unless the leg dipped. *)

val clear_late : t -> Grid_walker.Leg_walker.t -> watch_ms:int -> int
(** {!Grid_walker.Leg_walker.clear_late_interrupts}, each wait ended by
    {!settled}. *)
