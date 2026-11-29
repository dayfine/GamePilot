(** The wild foe's status as BDSP's battle HUD shows it: the Sleep or Paralysis
    pill that cross-fades with the foe's level on its plate.

    GamePilot's own module (not in the fork), over
    {!Bdsp_readers.Battle_hud.foe_asleep} and
    {!Bdsp_readers.Battle_hud.foe_paralyzed}. Both pills are read whatever the
    status move inflicts: a foe's Rest swaps paralysis for sleep, and a sleeping
    foe must not draw another status move (it fails). Only the Sleep pill has
    been seen on a console; the Paralysis pill's colour is drawn from its badge
    art. *)

val shown : Effects.measurements -> Pokemon_catch.Catch_state.foe_status option
(** The pill on this frame: {!Pokemon_catch.Catch_state.Asleep},
    {!Pokemon_catch.Catch_state.Paralyzed}, or
    {!Pokemon_catch.Catch_state.Healthy} when neither shows; [None] when neither
    probe is in the frame. *)

val sample :
  cycle_ms:int ->
  Effects.measurements ->
  Pokemon_catch.Catch_state.foe_status option
(** {!shown} on the given frame; when that is healthy and [cycle_ms] is
    positive, the next frames are watched for up to [cycle_ms] for a pill fading
    in before the foe counts as healthy. *)
