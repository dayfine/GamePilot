(** Reader: BDSP's post-battle EXP panel, the party list down the left of the
    screen with each member's level bar and EXP gained ("+3427"), shown after
    the "caught" text of a successful catch (and after a won battle).

    GamePilot's own reader (not in the fork). Three [color_stats] boxes must all
    hold their colour: the first party card's blue band, the panel's cyan
    right-hand strip below the last card, and the panel's pale floor under the
    cards. None of them reads text, so the game language does not matter. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The three panel probes, relative to [picture]. *)

val shown : Effects.measurements -> bool
(** [true] when all three panel boxes hold the panel's colours; [false] when any
    differs or is absent from the frame. *)
