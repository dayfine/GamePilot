(** Reads Pokémon HOME's shared PNG templates (tile art, title, "/300" counter
    slash, and digits 0–9) from [src/pokemon/home/assets/] together with a
    game's HOME game-list icon. *)

val load : game_icon_path:string -> (Home_bank.templates, string) result
(** Load Pokémon HOME's shared templates and the game icon at [game_icon_path]
    (a repo-relative path). *)
