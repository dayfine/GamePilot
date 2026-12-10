(** Run-option declarations and parser for {!Box_sync} programs: one contiguous
    range ([home_start], [box_count]) or a list of HOME boxes ([home_boxes]),
    synced in one Pokémon HOME session. *)

val home_start_key : string
(** Run option key ["home_start"]. *)

val box_count_key : string
(** Run option key ["box_count"]. *)

val home_boxes_key : string
(** Run option key ["home_boxes"]. *)

val default_home_start : int
(** Default first HOME box: 241. *)

val default_box_count : int
(** Default number of consecutive boxes: 10. *)

val decls : game_boxes:int -> Run_options.declared list
(** Declared [home_start], [box_count] and [home_boxes] options for a game with
    [game_boxes] boxes. *)

val ranges_of_boxes : game_boxes:int -> int list -> Box_sync.config list
(** Increasing HOME boxes as ranges: each run of consecutive boxes is one range,
    cut at [game_boxes] boxes. *)

val of_options :
  game_boxes:int -> Run_options.t -> (Box_sync.config list, string) result
(** Parse and validate the ranges to sync: [home_boxes] when given (refused
    together with [home_start] or [box_count]), otherwise the one range
    [home_start] .. [home_start + box_count - 1] (defaults 241 and 10). *)
