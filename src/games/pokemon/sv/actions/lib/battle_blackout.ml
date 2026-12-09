open Sv_readers

(* Switch.Black_screen's thresholds, on boxes that read sums of 21 and 0 on
   the loss's black screen. *)
let black_max_rgb_sum = 100.
let black_max_stddev_sum = 10.
let party_rows = 6
let menu_rows = 4

let black_box m id =
  match Switch.Solid_color.stats m id with
  | Some { mean; stddev } ->
      Switch.Solid_color.sum mean <= black_max_rgb_sum
      && Switch.Solid_color.sum stddev <= black_max_stddev_sum
  | None -> false

let black_court m =
  List.for_all (black_box m)
    (List.init party_rows Battle_party_menu.row_id
    @ List.init menu_rows Battle_menu.row_id)

let shown m = black_court m && Dialog_box.grey_box m

let reason =
  "the battle was lost: a talk on a black screen (the party blacked out)"
