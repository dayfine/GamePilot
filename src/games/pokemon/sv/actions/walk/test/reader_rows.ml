(* A dev program: what the walking and battle readers say of a folder of
   frames, one line per frame and reader (tab separated: image, reader,
   reading). The daemon's probe_images measures the frames in between:

     reader_rows.exe spec ROOT > spec.json
     probe_images --spec spec.json --viewport native --dt-ms 200 *.jpg > p.jsonl
     reader_rows.exe read MS p.jsonl > rows.tsv

   ROOT is the repo's root, absolute, for the templates. The images must be in
   the order they were taken, MS apart (probe_images' --dt-ms), for the readers
   that look at more than one frame: the stall watches and the ground
   centring. *)
open Sv_readers

let native : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. }
let surfaces = Corridor_surface.[ Grass; Rock_trail; Cave_stone ]

let probes ~root =
  let picture = native in
  List.concat
    [
      Overworld.probes ~picture;
      Overworld_pokemon.probes ~picture;
      Overworld_pokemon.cave_probes ~picture;
      Alert_mark.probes ~picture;
      Curious_mark.probes ~picture;
      Walkable_ground.probes ~picture;
      Ground_ahead.probes ~picture;
      Far_band.probes ~picture;
      List.concat_map (Corridor_surface.probes ~picture) surfaces;
      Sv_walk.Visual_stall.probes ~picture;
      Dialog_box.probes ~picture;
      Battle_menu.probes ~picture;
      Battle_intro_arrow.probes ~picture;
      Battle_hp.probes ~picture;
      Battle_hp.bar_probes ~picture;
      Battle_status_card.probes ~picture ~targets:[];
      Battle_move_menu.probes ~picture;
      Yes_no.probes ~picture;
      White_a_button.probes ~picture
        ~template:(Filename.concat root White_a_button.template);
      Talk_menu.probes ~picture;
    ]

let bool b = if b then "yes" else "no"
let slot = Option.fold ~none:"none" ~some:string_of_int
let list f = function [] -> "none" | l -> String.concat ";" (List.map f l)
let box x y w h = Printf.sprintf "%.0f,%.0f,%.0f,%.0f" x y w h
let three = Printf.sprintf "%.3f %.3f %.3f"

let sighting (s : Overworld_pokemon.sighting) =
  Printf.sprintf "%s,%.2f" (box s.x s.y s.w s.h) s.grass

let row_of_shares a =
  String.concat " " (Array.to_list (Array.map (Printf.sprintf "%.2f") a))

let dialog m =
  match Dialog_box.read m with
  | No_dialog -> "none"
  | Printing -> "printing"
  | Finished -> "finished"

let yes_no m =
  match Yes_no.read m with
  | On_yes -> "yes"
  | On_no -> "no"
  | Not_shown -> "none"

let ground (m : Effects.measurements) =
  let g = Walkable_ground.read m in
  Printf.sprintf "%s left_hazard=%s right_hazard=%s anchor=%.4f"
    (three g.left g.centre g.right)
    (bool g.left_hazard) (bool g.right_hazard) g.player_anchor

let surface m s =
  let c = Corridor_surface.read s m in
  ( "corridor_" ^ Corridor_surface.surface_to_string s,
    three c.left c.centre c.right )

let single m =
  let ahead = Ground_ahead.read m in
  [
    ("overworld", bool (Overworld.shown m));
    ("pokemon_grass", list sighting (Overworld_pokemon.sightings m));
    ("pokemon_cave", list sighting (Overworld_pokemon.cave_sightings m));
    ( "alert_mark",
      list
        (fun (k : Alert_mark.mark) -> box k.x k.y k.w k.h)
        (Alert_mark.marks m) );
    ( "curious_mark",
      list
        (fun (k : Curious_mark.mark) -> box k.x k.y k.w k.h)
        (Curious_mark.marks m) );
    ("walkable_ground", ground m);
    ("ground_ahead", row_of_shares ahead.near ^ " | " ^ row_of_shares ahead.far);
    ("dialog_box", dialog m);
    ("battle_menu", slot (Battle_menu.read m));
    ("battle_intro_arrow", bool (Battle_intro_arrow.shown m));
    ("battle_move_menu", slot (Battle_move_menu.read m));
    ("battle_move_menu_pp", slot (Battle_move_menu.shown_with_pp m));
    ("battle_status_card", bool (Battle_status_card.is_open m));
    ("yes_no", yes_no m);
    ("white_a_button", bool (White_a_button.shown m));
    ("talk_menu", bool (Talk_menu.on_top_row m));
  ]
  @ List.map (surface m) surfaces

let hp m =
  let fraction =
    Option.fold ~none:"none" ~some:(Printf.sprintf "%.2f")
      (Battle_hp.fraction m)
  in
  Printf.sprintf "%s low=%s" fraction (bool (Battle_hp.is_low m))

type memory = {
  stall : Sv_walk.Visual_stall.t;
  centring : Sv_walk.Ground_centering.state;
  band : (float * Gray_pgm.t) option;  (** the band a second ago *)
}

(* Live_corridor's stall sample: the band's mean change over about a second. *)
let band_every_ms = 950.

let band_change memory (m : Effects.measurements) =
  match (memory.band, Far_band.read m) with
  | Some (t, a), Some b when m.t_ms -. t >= band_every_ms ->
      let mad = Sv_walk.Corridor_edges.far_band_mad a b in
      (Printf.sprintf "%.2f" mad, Some (m.t_ms, b))
  | (Some _ as band), _ -> ("-", band)
  | None, band -> ("-", Option.map (fun b -> (m.t_ms, b)) band)

let centring_reading (g : Walkable_ground.reading) :
    Sv_walk.Ground_centering.reading =
  {
    left_walkable = g.left;
    center_walkable = g.centre;
    right_walkable = g.right;
    left_hazard = g.left_hazard;
    right_hazard = g.right_hazard;
    player_anchor = g.player_anchor;
  }

let over_time memory (m : Effects.measurements) =
  let stall, verdict =
    Sv_walk.Visual_stall.update memory.stall ~t_ms:m.t_ms m
  in
  let stalled =
    match verdict with
    | Moving -> "moving"
    | Stalled ms -> Printf.sprintf "stalled %d" ms
  in
  let centring, deg =
    Sv_walk.Ground_centering.step memory.centring
      (centring_reading (Walkable_ground.read m))
  in
  let fell = bool (Sv_walk.Ground_centering.fell centring) in
  let change, band = band_change memory m in
  ( { stall; centring; band },
    [
      ("visual_stall", stalled);
      ("ground_centering", Printf.sprintf "%.1f fell=%s" deg fell);
      ("far_band_change", change);
    ] )

let print_rows ~ms images =
  let start =
    {
      stall = Sv_walk.Visual_stall.create ();
      centring = Sv_walk.Ground_centering.initial;
      band = None;
    }
  in
  let step (i, memory) (image, probes) =
    let m : Effects.measurements =
      { seq = i; t_ms = float_of_int i *. ms; probes }
    in
    let memory, timed = over_time memory m in
    List.iter
      (fun (reader, reading) ->
        Printf.printf "%s\t%s\t%s\n" image reader reading)
      (single m @ [ ("battle_hp", hp m) ] @ timed);
    (i + 1, memory)
  in
  ignore (List.fold_left step (0, start) images)

let () =
  match Sys.argv with
  | [| _; "spec"; root |] ->
      let request =
        Wire.json_of_message
          (Request { id = 1; call = Subscribe (probes ~root) })
      in
      print_endline
        (Yojson.Safe.to_string (Yojson.Safe.Util.member "params" request))
  | [| _; "read"; ms; path |] ->
      print_rows ~ms:(float_of_string ms)
        (Image_probe_fixtures.read_image_probes path)
  | _ -> prerr_endline "usage: reader_rows spec ROOT | read MS PROBES.jsonl"
