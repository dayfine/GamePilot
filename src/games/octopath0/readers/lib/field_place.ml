type t = { at_sea : bool; can_land : bool; boat : bool; octopus_lookout : bool }

(* Two patches of the sea map with nothing drawn on them. *)
let sea_map : (string * Switch.Native_box.t) list =
  [
    ("octopath0.sea_map.left", { x = 1600; y = 940; w = 40; h = 40 });
    ("octopath0.sea_map.right", { x = 1740; y = 940; w = 40; h = 40 });
  ]

let landmarks : (Screen_template.t * Switch.Native_box.t) list =
  [
    (Boat, { x = 840; y = 800; w = 200; h = 180 });
    (Octopus_lookout, { x = 850; y = 40; w = 270; h = 195 });
  ]

(* The word beside the prompt's A. The prompt is drawn a little lower and
   larger when the ship is right at the shore; the box holds the word in both. *)
let prompt_id = "octopath0.field.prompt"
let prompt_box : Switch.Native_box.t = { x = 915; y = 350; w = 130; h = 70 }
let id t = "octopath0.field." ^ Screen_template.file t

let probes ~names ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    sea_map
  @ Screen_text.probe ~picture ~id:prompt_id prompt_box
  @ List.concat_map
      (fun (t, box) -> Screen_template.probe ~names ~picture ~id:(id t) t box)
      landmarks

(* The map's plain grey, (163, 170, 169): its channels stay close together
   whatever the capture's brightness (0.9 to 1.1 times) or tint (12 levels). *)
type grey = { least : float; most : float; spread : float; stddev_sum : float }

let map_grey = { least = 138.; most = 198.; spread = 26.; stddev_sum = 20. }

let is_map_grey (s : Switch.Solid_color.stats) =
  let { Wire.r; g; b } = s.mean in
  let least = Float.min r (Float.min g b)
  and most = Float.max r (Float.max g b) in
  least > map_grey.least && most < map_grey.most
  && most -. least <= map_grey.spread
  && Switch.Solid_color.sum s.stddev <= map_grey.stddev_sum

let read m =
  let shows t = Screen_template.shows m (id t) in
  {
    at_sea =
      List.for_all
        (fun (id, _) -> Switch.Solid_color.holds m id is_map_grey)
        sea_map;
    can_land =
      Screen_text.find [ (Game_words.landing, true) ] m prompt_id = Some true;
    boat = shows Boat;
    octopus_lookout = shows Octopus_lookout;
  }
