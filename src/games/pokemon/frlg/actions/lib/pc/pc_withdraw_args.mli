(** [pc_withdraw]'s args read into the picks {!Pc_withdraw_steps} takes:
    optional ["species"], one or a list, and optional ["holding"]: ["nothing"]
    (default) or ["anything"]. *)

val of_args :
  where:string -> Json_field.obj -> (Pc_withdraw_steps.pick list, string) result
(** One pick per species named, or one for any Pokémon when none is. *)
