(** Reader: the Switch HOME menu (lit or dimmed) and the user-select screen,
    told from a game's picture. Ported from NintendoSwitch_HomeMenuDetector.cpp
    and NintendoSwitch_StartGameUserSelectDetector.cpp.

    Differs from the fork: probes are clipped to the daemon's game picture
    ({!Picture_box}), omitting the user-icons box when it falls outside; adds
    dimmed dark-theme HOME detection and cursor/game-tile identification across
    the four whole tiles in view (tolerating capture-card colour shifts). *)

type tile_color = { min : int * int * int; max : int * int * int }
(** The colour range most of a game's tile art is in. *)

(** Which Switch system screen is currently visible. *)
type t =
  | Home of { cursor : int option; game_tile : int option }
      (** The HOME menu: the tile the cursor is on and the first tile showing
          the game's colour, each 0-based from the left of the tiles in view,
          when one does. [cursor] is [None] when the cursor is off the row (on
          the buttons below it). *)
  | Home_dimmed
      (** The HOME menu, dimmed after a while untouched: too dark to read its
          cursor and tiles. Any press brings the light back. *)
  | User_select  (** "Who is using the software?" *)
  | Elsewhere  (** Neither: the game, or a screen on the way to it. *)

val tiles : int
(** 4: the whole tiles in view, read from the left. *)

val tile_x : int -> float
(** Tile [k]'s left edge in view (0 the leftmost whole tile), a fraction of the
    frame's width: 0.098 and then every 0.2125. The row scrolls a whole tile at
    a time, so a tile in view always sits on one of these edges. *)

val probes : picture:Wire.box -> tile_color -> Wire.probe_spec list
(** The probes [read] needs, the game's tile colour among them, for a game
    picture at [picture] in the frame (the [hello]'s viewport). *)

val read : Effects.measurements -> t
(** [Elsewhere] also when a probe is missing. *)

val cursor : Effects.measurements -> int option
(** The tile in view the cursor's cyan frame is on (0-based from the left), by
    {!probes}' strips above the tiles alone, as {!Home}'s [cursor] but without
    telling HOME from other screens: a caller that already knows HOME is shown
    (it pressed HOME) reads a game's tile under it. *)

val lit : Effects.measurements -> bool
(** [read] is {!Home}: the HOME menu, lit (a dimmed one, the user select and
    anything else are not). *)

val black : Effects.measurements -> bool
(** The whole picture is black: dark and flat (its channels' means summing under
    80, their stddevs under 24). A launch's loading screen, and also the capture
    card's black during a game's fade between screens. *)

val to_string : t -> string
(** Short human-readable summary of a {!t} reading for logs. *)
