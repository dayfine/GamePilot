let rows = 6

(* GBA pixels, as Pc_screen's: its patch of the menu's white, and its arrow
   boxes under WITHDRAW from a row higher. *)
let white_id = "pc.move_menu.white"

let white_patch : Wire.box =
  Game_pixels.box { x = 205.; y = 72.; w = 25.; h = 14. }

let first_arrow : Wire.box = { x = 151.; y = 28.; w = 7.; h = 10. }
let row_pitch = 16.

let arrows =
  List.init rows (fun row ->
      ( Printf.sprintf "pc.move_menu.row%d" row,
        Game_pixels.box
          {
            first_arrow with
            y = first_arrow.y +. (row_pitch *. float_of_int row);
          } ))

let arrow_dark = 0.25

(* Between the pink-stars wallpaper's lavender, 605, and the menu's white a
   tenth darker, 683. *)
let min_white_sum = 645.

(* The arrow's ink is about 101 a channel, the menu's white 253. *)
let dark : Color_count.range =
  { low = { r = 0; g = 0; b = 0 }; high = { r = 140; g = 140; b = 140 } }

let probes =
  Solid_color.probe ~id:white_id white_patch
  :: List.map (fun (id, b) -> Color_count.probe ~id b dark) arrows

let has_arrow m (id, _) =
  match Color_count.share m id with
  | Some share -> share >= arrow_dark
  | None -> false

let cursor m =
  if
    not
      (Solid_color.holds m white_id (fun s ->
           Solid_color.is_white ~min_sum:min_white_sum s))
  then None
  else
    match List.filter (has_arrow m) arrows with
    | [ lit ] -> List.find_index (fun a -> a = lit) arrows
    | _ -> None
