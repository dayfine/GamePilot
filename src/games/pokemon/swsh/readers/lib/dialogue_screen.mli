(** Registered English dialogue prompts and X-menu objectives on SwSh. *)

type template
(** A label's template asset and its search area. *)

type prompt
(** Readers for a question, its advance arrow, and its selected Yes choice. *)

val prompt : string -> prompt option
(** Find a question registered under the plan's prompt name. *)

val objective : string -> template option
(** Find an X-menu objective registered under the plan's objective name. *)

val prompt_templates : prompt -> template list
(** The assets needed to read the prompt. *)

val file : template -> string
(** The repository-relative asset to upload. *)

val probe :
  picture:Wire.box ->
  template ->
  hash:Effects.template_hash ->
  Wire.probe_spec option
(** Match an uploaded asset in its search area within the game picture. *)

val shown : template -> Effects.measurements -> bool
(** Whether a frame contains the expected label. *)

val question_ready : prompt -> Effects.measurements -> bool
(** The expected text and its advance arrow or selected Yes are visible. *)

val yes_selected : prompt -> Effects.measurements -> bool
(** The frame contains both the expected question and its selected Yes. *)
