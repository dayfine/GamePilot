(** {!Battle_level_up_steps} on the console: each read subscribes the probes it
    needs ({!Sv_readers.Evolution_scene}, {!Sv_readers.Dialog_box},
    {!Sv_readers.Yes_no}, {!Sv_readers.Move_learn_choice} and
    {!Sv_readers.Move_list}) for one fresh frame, so a battle or a walk pays for
    them only while an evolution or a move to learn is answered, and a wire log
    recorded with none of them replays as before. *)

val game_steps :
  picture:Wire.box -> log:(string -> unit) -> Pokemon_battle.Level_up.game_steps
(** The steps, logging through [log]. *)
