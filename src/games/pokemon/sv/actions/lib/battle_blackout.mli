(** What a lost battle shows on one frame, for {!Battle_steps}: the court gone
    black and the line about rushing the fainted party to a Pokécenter printing
    in a person's light grey dialog box on it, before the overworld at the last
    Pokécenter. Seen after Atticus at the Poison base and in Levincia's gym
    test.

    A won battle's fade to a cutscene is black too, for up to 3.2 s, but with no
    dialog box, so black alone is no loss. A fade's near-black band passes
    {!Sv_readers.Dialog_box.read}'s teal box, so only the grey box counts
    ({!Sv_readers.Dialog_box.grey_box}). The fork's run_trainer_battle_press_A
    reads no loss: it presses A until the overworld. *)

val shown : Effects.measurements -> bool
(** Every party-row ({!Sv_readers.Battle_party_menu}) and action-menu
    ({!Sv_readers.Battle_menu}) box the battle already reads, left and right of
    the dialog box, black as {!Switch.Black_screen} reads black (means summing
    to 100 at most, stddevs to 10), and the grey dialog box up. No probe of its
    own: the dialog box's probes come from the story's walk probes or
    [confirm_intro]'s; with them missing, no loss is read. *)

val reason : string
(** The failure a battle that reads {!shown} gives. *)
