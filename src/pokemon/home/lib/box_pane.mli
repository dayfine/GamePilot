(** The box screen's live reads, cursor moves and presses, for {!Box_sync}'s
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

val find_cursor : Box_view.pane -> (Box_view.slot, string) result
(** The cursor's slot on the pane ({!Box_view.cursor_slot}, its probes
    subscribed), read within 2 s. *)

val expect_cursor : Box_view.slot -> (unit, string) result
(** The cursor reads on the slot within 2 s. *)

val walk : Wire.button list -> unit
(** Each D-pad press of a route (80 ms, released 150). *)

val to_game_pane : unit -> unit
(** Right 6 times (80 ms, released 150): from HOME's box to the same row and
    column of the game's, a held group carried along. *)

val to_home_pane : unit -> unit
(** Left 6 times: from the game's box to the same row and column of HOME's. *)

val ensure_multi_select : log:(string -> unit) -> unit -> (unit, string) result
(** Green Multi-Select mode's icon shows within 2 s, or press ZR (100 ms,
    released 400) and read again, 3 presses at most. *)

val select : Wire.button list -> unit
(** Press a selection: its first A (100 ms, released 260), the D-pad presses (80
    ms, released 140), its last A (released 350). *)

val select_full_box : Cursor_route.corner -> unit
(** From the corner in Green Multi-Select mode, select the whole 6x5 box
    ({!Cursor_route.selection}) with {!select}. *)

val drop_box : unit -> unit
(** A (100 ms, released 480): drop the held group. *)

val cancel_hold : unit -> unit
(** B (100 ms, released 480): HOME puts the held group back in its slots. *)

val await_drop : Box_view.pane -> Home_message.drop
(** After a drop from the pane, within 2 s: [Landed] when the pane reads empty
    and the other box holds Pokémon, {!Home_message.message} when HOME's message
    box shows, else [Not_landed]. *)

val home_boxes : int
(** 300: HOME's boxes, a ring. *)

val shortest_delta : current:int -> target:int -> int
(** Shortest signed step count from [current] to [target] on HOME's ring of
    boxes (in [-149 .. 150]). *)

val page : Wire.button -> int -> unit
(** Press L or R (100 ms, released 350) [n] times: page the box the cursor is
    on. *)

val goto_home_box : int -> (unit, string) result
(** Page HOME's box (the cursor on it) to the target, 10 pages at most between
    reads of its counter (500 ms after), 30 rounds at most. *)

val cursor_probes : Wire.probe_spec list
(** The cursor's probes over every slot of both boxes. *)
