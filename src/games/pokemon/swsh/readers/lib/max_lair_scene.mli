(** English labels for the Scientist's explanation and its resulting objective.
*)

type templates = {
  question : string;
  advance_arrow : string;
  yes_selected : string;
  objective : string;
}
(** Uploaded templates for the English prompts and the dialogue arrow. *)

val probes : picture:Wire.box -> templates -> Wire.probe_spec list
(** Read the labels within their native 1080p search areas. *)

val explanation_question : Effects.measurements -> bool
(** The Scientist is asking whether to explain Dynamax Adventures. *)

val advance_arrow : Effects.measurements -> bool
(** The dialogue is ready for the next input. *)

val yes_selected : Effects.measurements -> bool
(** Yes is selected in the choices above the dialogue. *)

val adventure_objective : Effects.measurements -> bool
(** The X menu shows the new Try a Dynamax Adventure objective. *)
