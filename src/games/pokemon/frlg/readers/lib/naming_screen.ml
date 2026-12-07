type page = Upper | Lower | Others
type key = { row : int; col : int }

let rows = 4

(* sPageColumnXPos: the letters in groups of three and four 12 apart, the
   full stop and comma column apart; the others 22 apart. *)
type letter_layout = {
  pitch : int;
  first_group : int;
  second_group : int;
  second_x : int;
  last_x : int;
}

let letters =
  { pitch = 12; first_group = 3; second_group = 4; second_x = 56; last_x = 123 }

type others_layout = { pitch : int; count : int }

let others = { pitch = 22; count = 6 }

type cursor_grid = { left : int; top : int; row_pitch : int }

(* The cursor's centre: x column + 38, y 88 + 16 row. *)
let cursor = { left = 38; top = 88; row_pitch = 16 }

type cursor_edge = { dx : int; dy : int; width : int; height : int }

(* The cursor's left edge: x centre - 6 to - 4, y centre - 6 to - 2. *)
let edge = { dx = 6; dy = 6; width = 3; height = 5 }

let letter_columns =
  Array.of_list
    (List.init letters.first_group (fun i -> letters.pitch * i)
    @ List.init letters.second_group (fun i ->
          letters.second_x + (letters.pitch * i))
    @ [ letters.last_x ])

let others_columns = Array.init others.count (fun i -> others.pitch * i)

let columns_x = function
  | Upper | Lower -> letter_columns
  | Others -> others_columns

let columns page = Array.length (columns_x page)
let column_x page col = (columns_x page).(col)

(* SetCursorPos: the cursor sprite's centre. *)
let centre_x page col = column_x page col + cursor.left
let centre_y row = cursor.top + (cursor.row_pitch * row)

(* Boxes here are stated in whole game pixels. *)
let box ~x ~y ~w ~h =
  Game_pixels.box { x = float x; y = float y; w = float w; h = float h }

(* The letter pages share one layout, so their edge boxes are the same. *)
let layout = function Upper | Lower -> "letters" | Others -> "others"

let edge_id page k =
  Printf.sprintf "naming.cursor.%s.r%dc%d" (layout page) k.row k.col

let edge_box page k =
  box
    ~x:(centre_x page k.col - edge.dx)
    ~y:(centre_y k.row - edge.dy)
    ~w:edge.width ~h:edge.height

let keys page =
  List.concat_map
    (fun row -> List.init (columns page) (fun col -> { row; col }))
    (List.init rows Fun.id)

let cursor_red : Color_count.range =
  { low = { r = 225; g = 0; b = 0 }; high = { r = 255; g = 150; b = 150 } }

let min_cursor_share = 0.3

let upper_blue : Color_count.range =
  { low = { r = 90; g = 140; b = 165 }; high = { r = 155; g = 205; b = 230 } }

let lower_orange : Color_count.range =
  { low = { r = 180; g = 125; b = 80 }; high = { r = 245; g = 190; b = 150 } }

let others_green : Color_count.range =
  { low = { r = 115; g = 155; b = 75 }; high = { r = 179; g = 220; b = 140 } }

let page_share = 0.8

let pages =
  [ (Upper, upper_blue); (Lower, lower_orange); (Others, others_green) ]

let page_id = function
  | Upper -> "naming.page.upper"
  | Lower -> "naming.page.lower"
  | Others -> "naming.page.others"

(* Right of the keys, and right of the entry's underscores. The entry's white
   must show too: a box screen's Forest wallpaper is the others page's green. *)
let patch_left = 168
let page_patch_top = 96
let page_patch_width = 8
let page_patch_height = 40
let entry_patch_top = 50
let entry_patch_width = 32
let entry_patch_height = 10

let patch =
  box ~x:patch_left ~y:page_patch_top ~w:page_patch_width ~h:page_patch_height

let entry_id = "naming.entry_white"

let entry_patch =
  box ~x:patch_left ~y:entry_patch_top ~w:entry_patch_width
    ~h:entry_patch_height

let entry_white : Color_count.range =
  { low = { r = 200; g = 200; b = 200 }; high = { r = 255; g = 255; b = 255 } }

let min_entry_white = 0.9

let probes =
  Color_count.probe ~id:entry_id entry_patch entry_white
  :: List.map
       (fun (page, range) -> Color_count.probe ~id:(page_id page) patch range)
       pages
  @ List.concat_map
      (fun page ->
        List.map
          (fun k ->
            Color_count.probe ~id:(edge_id page k) (edge_box page k) cursor_red)
          (keys page))
      [ Upper; Others ]

let at_least m id share =
  match Color_count.share m id with Some s -> s >= share | None -> false

let page m =
  if not (at_least m entry_id min_entry_white) then None
  else
    match
      List.filter (fun (p, _) -> at_least m (page_id p) page_share) pages
    with
    | [ (p, _) ] -> Some p
    | _ -> None

let key page m =
  match
    List.filter
      (fun k -> at_least m (edge_id page k) min_cursor_share)
      (keys page)
  with
  | [ k ] -> Some k
  | _ -> None
