type t =
  | Wild
  | Super_rod
  | Gift
  | Gift_dojo
  | Gift_fossil
  | Gift_eevee
  | Gift_lapras
  | Gift_starter
  | Gift_egg
  | Static_talk
  | Static_poke_flute
  | Static_walk_up
  | Static_talk_then_a
  | Roamer

let names =
  [
    (Wild, "wild");
    (Super_rod, "super_rod");
    (Gift, "gift");
    (Gift_dojo, "gift_dojo");
    (Gift_fossil, "gift_fossil");
    (Gift_eevee, "gift_eevee");
    (Gift_lapras, "gift_lapras");
    (Gift_starter, "gift_starter");
    (Gift_egg, "gift_egg");
    (Static_talk, "static_talk");
    (Static_poke_flute, "static_poke_flute");
    (Static_walk_up, "static_walk_up");
    (Static_talk_then_a, "static_talk_then_a");
    (Roamer, "roamer");
  ]

let all = List.map fst names
let wild ~fishing = if fishing then Super_rod else Wild
let name s = List.assoc s names

let of_name n =
  List.find_map (fun (s, key) -> if key = n then Some s else None) names

let starts_from = function
  | Gift_dojo | Gift_fossil | Gift_eevee | Gift_lapras | Gift_starter | Gift_egg
    ->
      Some Gift
  | Wild | Super_rod | Gift | Static_talk | Static_poke_flute | Static_walk_up
  | Static_talk_then_a | Roamer ->
      None
