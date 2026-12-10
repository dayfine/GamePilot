let slots = 30
let columns = 6

(* The icon's core in each slot, measured on mGBA and Switch frames: icons sit
   24 pixels apart, centred near x 99 + 24 col, their pictures low in the
   sprite. *)
let first_x = 90.
let first_y = 44.
let pitch = 24.
let core_w = 18.
let core_h = 12.

let slot_box p =
  let row = p / columns and col = p mod columns in
  Game_pixels.box
    {
      x = first_x +. (pitch *. float col);
      y = first_y +. (pitch *. float row);
      w = core_w;
      h = core_h;
    }

let dark : Color_count.range =
  { low = { r = 0; g = 0; b = 0 }; high = { r = 100; g = 100; b = 100 } }

let min_dark_share = 0.004
let slot_id p = Printf.sprintf "pc_box.slot.%d" p

let probes =
  List.init slots (fun p -> Color_count.probe ~id:(slot_id p) (slot_box p) dark)

let dark_share m p = Color_count.share m (slot_id p)

let occupied m =
  List.fold_right
    (fun share acc ->
      match (share, acc) with
      | Some s, Some l -> Some ((s >= min_dark_share) :: l)
      | _ -> None)
    (List.init slots (dark_share m))
    (Some [])
