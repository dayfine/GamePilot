(** Run-option declarations and parser for {!Box_sync} programs. *)

val home_start_key : string
(** Run option key ["home_start"]. *)

val box_count_key : string
(** Run option key ["box_count"]. *)

val default_home_start : int
(** Default first HOME box: 241. *)

val default_box_count : int
(** Default number of consecutive boxes: 10. *)

val decls : game_boxes:int -> Run_options.declared list
(** Declared [home_start] and [box_count] options for a game with [game_boxes]
    boxes. *)

val of_options :
  game_boxes:int -> Run_options.t -> (Box_sync.config, string) result
(** Parse and validate [home_start] and [box_count] from run options. *)
