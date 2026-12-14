(** The walks between the Four Island Day Care and its pond, and the start of
    Surf there, for the egg RNG's seed ID ({!Egg_seed_id}).

    Ported from [walk_from_daycare_to_pond], [walk_from_daycare_man_to_pond] and
    [walk_from_pond_to_daycare_man] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp], with
    the fork's holds and 300 ms releases. Where it differs: the fork tilts the
    left stick; this holds the D-pad, which walks the same. The fork's Surf
    start holds the stick down while mashing A; here Down and A are pressed
    together, then Down alone, 50 ms each, for the same 10 s. *)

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

val surf_presses : Wire.command list
(** Down with A, then Down alone, 50 ms each, for {!surf_try_ms}. *)

val after_surf_mash_ms : int
(** 2000: A mashed once the question shows, onto the water. *)

val start_surfing : log:(string -> unit) -> unit -> bool
(** {!surf_presses} until a dialog box shows ({!Frlg_readers.Dialog.dialog_up}),
    then A for {!after_surf_mash_ms}. [false] when no box showed: the fork logs
    "Failed to detect surf dialog" and goes on. *)

val walk_and_surf : log:(string -> unit) -> leg list -> unit -> bool
(** The legs, then {!start_surfing}. *)

val summary_exit_mash_ms : int
(** 5000: B mashed back to the overworld before the walk back. *)

val return_to_man : log:(string -> unit) -> unit -> unit
(** The fork's [held_frame_check] and [pickup_frame_check] start: B for
    {!summary_exit_mash_ms}, then {!pond_to_daycare_man}. *)
