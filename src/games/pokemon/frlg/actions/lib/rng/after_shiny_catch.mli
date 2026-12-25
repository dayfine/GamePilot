(** What follows the catch of a possible shiny: its dialogs, the overworld and
    the summary. The shiny is in the party but not saved, so a step that fails
    here may not end in a reset. *)

val finished : (unit -> 'a option) -> ('a, string) result
(** [finished finish]: what [finish] returns; an [Error] with the reason to give
    the person it is handed to when the dialogs did not end ([None]) or a step
    failed ({!Menu_input.Action_failed}: the overworld or the summary did not
    come up). *)
