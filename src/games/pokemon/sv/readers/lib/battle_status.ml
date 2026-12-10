let probe_id = "sv.battle_status_badge"

(* x 36 to 84, y 332 to 344 of a 640x360 frame: the badge's body, word and
   all. *)
let badge : Switch.Native_box.t = { x = 108; y = 996; w = 144; h = 36 }

(* The badge's lit magenta: red and blue high, green low. The word's white
   (green high), the card's navy and a purple Pokémon seen through the card
   (red as low as green, about (97, 96, 164)) fall outside. *)
let channel_max = 255
let magenta_min_r = 120
let magenta_max_g = 80
let magenta_min_b = 140

let magenta : Wire.color_range =
  {
    min = (magenta_min_r, 0, magenta_min_b);
    max = (channel_max, magenta_max_g, channel_max);
  }

let min_share = 0.12

let probes ~picture =
  match Switch.Native_box.probe_box ~picture badge with
  | None -> []
  | Some box ->
      [
        Wire.color_count_probe ~id:probe_id ~box ~delivery:Every
          ~min:magenta.min ~max:magenta.max;
      ]

let share m = Switch.Color_share.read m probe_id
let poisoned m = match share m with None -> false | Some s -> s >= min_share
