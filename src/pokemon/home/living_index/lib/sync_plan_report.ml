let int n = `Int n
let ints ns = `List (List.map int ns)
let seconds_per_minute = 60.
let tenths = 10.

let minutes seconds =
  `Float (Float.round (seconds /. seconds_per_minute *. tenths) /. tenths)

let move_text = function
  | Sync_time.Whole -> "whole"
  | Groups groups -> string_of_int groups

let box (box : Sync_plan.box) =
  `Assoc
    [
      ("home_box", int box.home_box);
      ("move", `String (move_text box.move));
      ("unread_slots", ints box.unread);
      ("staying_slots", ints box.staying);
      ("moving_slots", ints box.moving);
    ]

let overflow (o : Sync_plan.overflow) =
  `Assoc
    [
      ("national_dex", int o.national);
      ("box", int o.place.box);
      ("slot", int o.place.slot);
      ("odd_box_copy", `String (Slot_audit.outcome_name o.why));
    ]

let grouped name boxes seconds =
  ( name,
    `Assoc
      [
        ("home_boxes", `List (List.map ints boxes));
        ("saves", int (2 * List.length boxes));
        ("estimated_minutes", minutes seconds);
      ] )

let json (plan : Sync_plan.t) =
  `Assoc
    [
      ("game", `String (Slot_audit.game_name plan.game));
      ("wanted_species", int plan.wanted);
      ("registered", int plan.registered);
      ("boxes", `List (List.map box plan.boxes));
      grouped "ranges_today" plan.ranges plan.seconds;
      grouped "multi_box_passes" plan.passes plan.pass_seconds;
      ("needs_overflow_copy", `List (List.map overflow plan.overflow));
    ]

let box_header =
  [ "home_box"; "move"; "unread_slots"; "staying_slots"; "moving_slots" ]

let slots ns = String.concat "," (List.map string_of_int ns)

let box_row (box : Sync_plan.box) =
  [
    string_of_int box.home_box;
    move_text box.move;
    slots box.unread;
    slots box.staying;
    slots box.moving;
  ]

let box_rows (plan : Sync_plan.t) = List.map box_row plan.boxes

let tsv plan =
  String.concat "\n"
    (List.map (String.concat "\t") (box_header :: box_rows plan))
  ^ "\n"
