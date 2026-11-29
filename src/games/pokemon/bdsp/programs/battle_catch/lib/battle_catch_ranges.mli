(** The ranges and defaults of [bdsp.battle_catch]'s integer options, as the
    registry entry ([Program_registry.Bdsp_battle_catch_options]) declares them,
    and the reader that checks a given value against them. Split from
    {!Battle_catch_options} to keep that decoder within the file-length limit.
*)

type limits = {
  max_slot : int;
  max_move : int;
  floor_min_pct : int;
  floor_max_pct : int;
  default_floor_pct : int;
  default_max_balls : int;
  max_balls : int;
  min_turns : int;
  default_max_turns : int;
  max_turns : int;
  pocket_bound : int;
  max_row : int;
  default_status_move : int;
  max_status_tries : int;
  default_fs_move : int;
  default_wall_slot : int;
}
(** Bounds and defaults of the integer options. *)

val lim : limits
(** The values {!Battle_catch_options} decodes against. *)

val int_opt :
  key:string ->
  default:int ->
  min:int ->
  max:int ->
  Run_options.t ->
  (int, string) result
(** [key]'s value, or [default] when not given; an error names the key and its
    range when the value is outside [min .. max]. *)
