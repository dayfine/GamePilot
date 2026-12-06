(** Which party member a program's items go to: the option [slot], a party slot
    from 1 to 6, 1 when not given (the Pokédex rewards program's Exp. Candies).
*)

val key : string
(** ["slot"]. *)

val decl : Run_options.declared
(** The option [slot] (1 to 6, default 1), for the registry entry. *)

val of_options : Run_options.t -> (int, string) result
(** The run's slot; [Error] when the run's options lack it (a declaration other
    than {!decl}). *)
