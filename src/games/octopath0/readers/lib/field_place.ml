type t = { at_sea : bool; can_land : bool; boat : bool; octopus_lookout : bool }

(* Two patches of the sea map with nothing drawn on them. *)
let sea_map : (string * Switch.Native_box.t) list =
  [
    ("octopath0.sea_map.left", { x = 1600; y = 940; w = 40; h = 40 });
    ("octopath0.sea_map.right", { x = 1740; y = 940; w = 40; h = 40 });
  ]

let landmarks : (Screen_template.t * Switch.Native_box.t) list =
  [
    (Prompt_land, { x = 780; y = 290; w = 330; h = 150 });
    (Prompt_land_near, { x = 780; y = 290; w = 330; h = 150 });
    (Boat, { x = 840; y = 800; w = 200; h = 180 });
    (Octopus_lookout, { x = 850; y = 40; w = 270; h = 195 });
  ]

let id t = "octopath0.field." ^ Screen_template.file t

let probes ~names ~picture =
  List.concat_map
    (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
    sea_map
  @ List.concat_map
      (fun (t, box) -> Screen_template.probe ~names ~picture ~id:(id t) t box)
      landmarks

(* The map's plain grey: (163, 170, 169), within 20 per channel. *)
type grey = { least : float; most : float; stddev_sum : float }

let map_grey = { least = 150.; most = 185.; stddev_sum = 20. }

let is_map_grey (s : Switch.Solid_color.stats) =
  let { Wire.r; g; b } = s.mean in
  List.for_all (fun c -> c > map_grey.least && c < map_grey.most) [ r; g; b ]
  && Switch.Solid_color.sum s.stddev <= map_grey.stddev_sum

let read m =
  let shows t = Screen_template.shows m (id t) in
  {
    at_sea =
      List.for_all
        (fun (id, _) -> Switch.Solid_color.holds m id is_map_grey)
        sea_map;
    can_land = shows Prompt_land || shows Prompt_land_near;
    boat = shows Boat;
    octopus_lookout = shows Octopus_lookout;
  }
