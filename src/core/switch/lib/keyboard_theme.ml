module L = Wire.Line_shares

type luma_bounds = {
  neutral_within : int;
  dark_low : int;
  dark_high : int;
  light_low : int;
  light_high : int;
}

let luma =
  {
    neutral_within = 15;
    dark_low = 40;
    dark_high = 135;
    light_low = 200;
    light_high = 250;
  }

let neutral =
  L.
    [
      { weights = (1, -1, 0); op = Less; value = luma.neutral_within };
      { weights = (-1, 1, 0); op = Less; value = luma.neutral_within };
      { weights = (0, 1, -1); op = Less; value = luma.neutral_within };
      { weights = (0, -1, 1); op = Less; value = luma.neutral_within };
    ]

let between low high =
  L.
    [
      { weights = (1, 0, 0); op = Greater; value = low };
      { weights = (1, 0, 0); op = Less; value = high };
    ]

let dark_id prefix = prefix ^ ".keys_dark"
let light_id prefix = prefix ^ ".keys_light"

let probes ~prefix ~box =
  List.filter_map Result.to_option
    [
      Wire.line_shares_probe ~id:(dark_id prefix) ~box ~delivery:Every
        ~test:(neutral @ between luma.dark_low luma.dark_high);
      Wire.line_shares_probe ~id:(light_id prefix) ~box ~delivery:Every
        ~test:(neutral @ between luma.light_low luma.light_high);
    ]

let mean = function
  | [] -> 0.
  | xs -> List.fold_left ( +. ) 0. xs /. float_of_int (List.length xs)

let share m id =
  match Effects.probe m id with
  | Some (Wire.Line_shares t) -> mean t.rows
  | _ -> 0.

let min_keys_share = 0.55

let keys_shown ~prefix m =
  share m (dark_id prefix) > min_keys_share
  || share m (light_id prefix) > min_keys_share
