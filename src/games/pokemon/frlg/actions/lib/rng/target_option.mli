(** The run option that picks a program's target species
    ([--options target=<species>]), read by an action through its
    ["species_option"]: one rule for every targets table ({!Static_targets},
    {!Gift_targets}). GamePilot's own. *)

val resolve :
  ids:string list -> find:(string -> 'a option) -> string -> ('a, string) result
(** The table's entry of this species ([find]); [Error] names every species of
    the table ([ids]) for an unknown one. *)

val arg :
  ids:string list ->
  find:(string -> 'a option) ->
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (string * 'a option, string) result
(** An action's ["species"], and with ["species_option"] (a run option's key)
    that option's value when the run gives one, else the plan's species, which
    must be in the table ({!resolve}): the species, and its entry when
    ["species_option"] is given. *)
