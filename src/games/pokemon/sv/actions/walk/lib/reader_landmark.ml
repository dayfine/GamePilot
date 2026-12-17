module Item_beam = Sv_readers.Item_beam

let px v = int_of_float (Float.round v)

let in_box (b : Camera_aim.box) (beam : Item_beam.beam) =
  let x = px beam.foot_x and y = px beam.foot_y in
  x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h

let sighting (beam : Item_beam.beam) : Camera_aim.sighting =
  { scale = 1.; left_px = px beam.foot_x; width_px = 0; score = 1. }

let beam_sighting area beams =
  Option.map sighting (List.find_opt (in_box area) beams)

let beam_watch ~picture (landmark : Camera_aim.landmark) :
    Switch.Landmark_aim.watch =
  {
    probes = Item_beam.probes ~picture;
    read =
      (fun m ->
        Option.to_list (beam_sighting landmark.area (Item_beam.beams m)));
  }

let watch ~picture (landmark : Camera_aim.landmark) =
  match landmark.matcher with
  | Colour_reader when landmark.template = Sv_rules.item_beam_landmark ->
      Some (beam_watch ~picture landmark)
  | Colour_reader | Colour_mse _ | Grey_ncc _ -> None
