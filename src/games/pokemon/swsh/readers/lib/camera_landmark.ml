type t = {
  id : string;
  asset : string;
  area : Switch.Native_box.t;
  target_x : int;
  tolerance_px : int;
}

let assets = "src/games/pokemon/swsh/assets/"

(* The station's lit clock face above its door, seen from 02.01's last turn.
   On the route's runs it scored 0.001-0.006 there and 0.02 or more on frames
   facing elsewhere. Aimed at x = 882, a 358-degree leg goes through the left
   side of the fence opening and in at the door; runs aimed 844-882 went in,
   943 hit the fence. The shortest tap moves the clock about 60 px, so the
   tolerance is half that or the aim bounces across the target. *)
let crown_tundra_station_clock =
  {
    id = "swsh.landmark.crown_tundra_station_clock";
    asset = assets ^ "crown-tundra-station-clock.png";
    area = { x = 400; y = 40; w = 1100; h = 360 };
    target_x = 882;
    tolerance_px = 30;
  }

let landmarks = [ ("crown_tundra_station_clock", crown_tundra_station_clock) ]
let find name = List.assoc_opt name landmarks
let max_score = 0.012

let probe ~picture landmark ~hash =
  Option.map
    (fun box ->
      Wire.template_match_probe ~id:landmark.id ~box ~delivery:Latest
        ~template:hash ())
    (Switch.Native_box.probe_box ~picture landmark.area)

let left_px landmark m =
  match Effects.probe m landmark.id with
  | Some (Wire.Template_match { score; x; _ }) when score <= max_score ->
      Some
        (int_of_float
           (Float.round (x *. float_of_int Switch.Native_box.frame_width)))
  | _ -> None
