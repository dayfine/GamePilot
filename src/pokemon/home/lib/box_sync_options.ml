let ( let* ) = Result.bind
let home_box_total = 300
let home_start_key = "home_start"
let box_count_key = "box_count"
let default_home_start = 241
let default_box_count = 10

let decls ~game_boxes : Run_options.declared list =
  [
    {
      key = home_start_key;
      value = Run_options.Int_range (1, home_box_total);
      presence = Run_options.Default (string_of_int default_home_start);
      doc = "First Pokémon HOME box (1..300) of the contiguous range to sync.";
    };
    {
      key = box_count_key;
      value = Run_options.Int_range (1, game_boxes);
      presence = Run_options.Default (string_of_int default_box_count);
      doc =
        Printf.sprintf
          "Number of consecutive HOME boxes to move into game boxes %d \
           downwards and return."
          game_boxes;
    };
  ]

let of_options ~game_boxes options =
  let home_start =
    Option.value ~default:default_home_start
      (Run_options.int options home_start_key)
  in
  let box_count =
    Option.value ~default:default_box_count
      (Run_options.int options box_count_key)
  in
  let cfg : Box_sync.config = { home_start; box_count; game_boxes } in
  let* () = Box_sync.validate_config cfg in
  Ok cfg
