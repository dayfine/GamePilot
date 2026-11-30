(** Dex Collection's money options, in the order its guide lists them: how many
    Rare Candies 20-sell-rare-candies sells and keeps, and how many coins
    21-game-corner-coins buys up to. *)

val options : Run_options.declared list
(** [sell-rare-candy], [keep-rare-candy] and [coins], all optional. *)
