(** The box screen's live reads and cursor moves on one pane, for {!Box_sync}'s
    game steps. Every error ends "; Pokémon HOME left open, unsaved". *)

(** What a box reads as. *)
type fill =
  | Empty  (** every slot reads empty *)
  | Holds_pokemon  (** at least one slot holds a Pokémon *)

val expect_home_box : int -> (unit, string) result
(** HOME's box counter reads the box within 2 s. *)

val expect :
  (Effects.measurements -> Box_view.pane -> bool) ->
  Box_view.pane ->
  string ->
  (unit, string) result
(** The pane's box meets the test within 2 s, or the message is the error. *)

val read : Box_view.pane -> (fill, string) result
(** The pane's box, 500 ms after a page turn and read again 300 ms later: an
    error when either read fails or they differ. *)

val cursor_to_first :
  log:(string -> unit) -> Box_view.pane -> (unit, string) result
(** Read the cursor's slot on the pane ({!Box_view.cursor_slot}, its probes
    subscribed), press Up and Left (80 ms, released 150) back to row 0 column 0,
    and confirm the cursor reads there. After a drop HOME leaves the cursor on
    the dropped group's first Pokémon, not on the box's first slot. *)

val to_game_pane : unit -> unit
(** Right 6 times (80 ms, released 150): from HOME's box to the same row and
    column of the game's, a held group carried along. *)

val to_home_pane : unit -> unit
(** Left 6 times: from the game's box to the same row and column of HOME's. *)

val cursor_probes : Wire.probe_spec list
(** The cursor's probes over every slot of both boxes. *)
