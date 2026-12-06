(** What a trainer battle's intro shows on one frame, for {!Battle_steps}'
    [confirm_intro]: a line waiting for A, or a battle menu already up. Its A
    goes only to a line, never blind: a blind A taken by the battle's first
    action menu picks Fight before the menu is read, and the battle then plays
    blind (02.15's welcome double battle, console A, 2026-12-05). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** {!Sv_readers.Dialog_box}'s and {!Sv_readers.Battle_intro_arrow}'s probes. *)

val line : Effects.measurements -> bool
(** A dialog box (printing, finished, or a challenge's prompt above one) or a
    boxless intro line's arrow (the trainer's "would like to battle!"). *)

val battle_screen : Effects.measurements -> bool
(** The action menu, the move menu or the send-in list is up. The action menu's
    white row text also lights the intro arrow's box while the menu fades in, so
    a line is pressed only while no battle screen shows. *)
