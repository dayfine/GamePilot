(** Reader: SV's evolution scene, by its swirling backdrop where the battle's
    menus would sit. It reads the boxes {!Battle_party_menu} and {!Battle_menu}
    already probe (their [Box_color] probes; {!probes} is theirs), so a battle
    that reads its menus reads the scene too, with no probe of its own.

    Before the evolution, from the scene's first frame and "What? <MON> is
    evolving!" until the flash, the six party-row boxes down the left are a
    saturated cyan and the action menu's first two rows on the right a pale
    lavender. The flash turns them white; after it the left reads a pale
    yellow-green and the right a peach until the Pokédex entry covers them. The
    backdrop is the scene's, not the Pokémon's. A cyan sky passes the left boxes
    but not the lavender right ones, which is why both are read.

    The fork (PokemonSV_WorldNavigation.cpp) has no evolution reader: its
    battles press A on a dialog and B never, which lets an evolution run. *)

(** The scene as shown. *)
type t =
  | Before
      (** The backdrop before the evolution: most left boxes cyan and both right
          boxes lavender. *)
  | Lit
      (** The flash or the backdrop after it: most left boxes bright and both
          right boxes reddish-white. Any white screen reads so too: it means the
          scene only while one is under way. *)
  | Not_shown  (** Any other screen. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** {!Battle_party_menu.probes} and {!Battle_menu.probes}. *)

val read : Effects.measurements -> t
(** The scene on the latest frame. *)
