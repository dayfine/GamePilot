(** {!Change_settings} on the console: its readers' probes on the game picture,
    the Options templates uploaded, each row's searches subscribed only while
    that row is set. *)

type templates
(** The Options row and value templates' bytes. *)

val read_templates : unit -> (templates, string) result
(** Every template {!Change_settings.settings} names, read from the repo
    ({!Sv_readers.Options_menu.row_template}, [value_template]). *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  templates ->
  (unit, Engine_run.Failure.cause) result
(** {!Change_settings.run} with the templates uploaded. *)
