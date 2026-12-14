(** The walks between the Four Island Day Care and its pond, and Surf's start
    there. Port of [walk_from_daycare_to_pond], [walk_from_daycare_man_to_pond]
    and [walk_from_pond_to_daycare_man]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp]).
    Differs: the D-pad, not the stick; Surf's question is sought by Down and A
    taps, A only once the player stands still, for the fork's 10 s of held stick
    and mashed A (see the .ml). *)

type leg = { button : Wire.button; hold_ms : int }
(** One timed hold, released for {!release_ms} after. *)

val release_ms : int
(** 300: the fork's release after each leg. *)

val daycare_to_pond : leg list
(** Below the Day Care door, just out of [leave_pokecenter]: Down 190 ms, Right
    2470 ms, Down 380 ms, to the pond's shore. *)

val daycare_man_to_pond : leg list
(** From the Day Care man after the pickup: Down 380 ms, Right 1340 ms, Down 300
    ms. *)

val pond_to_daycare_man : leg list
(** Off the pond to the man: Up 1080 ms, Left 1300 ms, Up 300 ms. *)

val presses : leg list -> Wire.command list
(** The legs as holds. *)

val surf_try_ms : int
(** 10000: how long Down and A are pressed for the Surf question. *)

val surf_cycle_ms : int
(** 1100: a Down tap, 600 ms for its bump into the water to end, an A tap, 300
    ms. *)

val surf_presses : Wire.command list
(** {!surf_cycle_ms} cycles for {!surf_try_ms}: nine Down and nine A taps. *)

val after_surf_mash_ms : int
(** 2000: A mashed once the question shows, onto the water. *)

val start_surfing : log:(string -> unit) -> unit -> bool
(** {!surf_presses} until a dialog box shows ({!Frlg_readers.Dialog.dialog_up}),
    then A for {!after_surf_mash_ms}. [false] when no box showed: the fork logs
    "Failed to detect surf dialog". *)

val walk_and_surf : log:(string -> unit) -> leg list -> unit -> bool
(** The legs, then {!start_surfing}. *)

val summary_exit_mash_ms : int
(** 5000: B mashed back to the overworld before the walk back. *)

val return_to_man : log:(string -> unit) -> unit -> unit
(** The fork's [held_frame_check] and [pickup_frame_check] start: B for
    {!summary_exit_mash_ms}, then {!pond_to_daycare_man}. *)
