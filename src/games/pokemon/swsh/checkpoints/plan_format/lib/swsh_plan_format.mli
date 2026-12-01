(** SwSh's plan format. Walks use screen-relative legs with a required screen
    endpoint. An end position, if promised, names a zone and optional spot. *)

include Engine_plan_format.Plan_format.PLAN_FORMAT with module T = Swsh_rules
