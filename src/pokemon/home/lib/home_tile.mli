(** Reader: whether the cursor is on Pokémon HOME's tile on the Switch's HOME
    menu, by the title over the row ({!Switch.Home_title}), and which of the
    four whole tiles in view is HOME's, by its art. Each tile's art (the HOME
    menu reader's slots, {!Switch.Home_screen}) is searched for the middle of
    Pokémon HOME's art (240x200 from its tile) by a [core.template_match@1]
    probe: 0.0067 at most on its tile, cursor on it or not, and 0.16 at least on
    the other games' tiles. *)

val probes :
  art:Effects.template_hash ->
  title:Effects.template_hash ->
  Wire.probe_spec list
(** The title's probe and the four tiles' probes, on the whole frame, with the
    art's and the title's templates. *)

val on_home_tile : Effects.measurements -> bool
(** The cursor is on Pokémon HOME's tile: {!Switch.Home_title} finds the title's
    "HOME" on HOME's title row, wherever the tile is scrolled. *)

val tile : Effects.measurements -> int option
(** The first tile (0 the leftmost) scoring {!max_score} or less. *)

val max_score : float
(** 0.05. *)

val tile_color : Switch.Home_screen.tile_color
(** Pokémon HOME's teal "HOME" lettering, for the HOME menu reader that closes
    and starts it: about 0.16 of its tile's art, and up to 0.10 of others', too
    little to tell tiles apart (hence the template); the HOME menu reader's
    cursor and HOME detection do not use it. *)
