type page = Main | Recovery | Formation | Items

type t = {
  page : page option;
  main_row : int option;
  healer : Character.t option;
  on_first_skill : bool;
  card_hands : Party_place.t list;
  healing_tab : bool;
  item_row : int option;
}

let title_id = "octopath0.menu.title"
let title_box : Switch.Native_box.t = { x = 40; y = 15; w = 190; h = 52 }

(* Over a page's list: the healer's name, or the bag's tab. *)
let heading_id = "octopath0.menu.heading"
let heading_box : Switch.Native_box.t = { x = 280; y = 108; w = 200; h = 50 }

let pages =
  [
    (Game_words.main_menu, Main);
    (Game_words.recovery, Recovery);
    (Game_words.formation, Formation);
    (Game_words.items, Items);
  ]

type hand_at = { id : string; box : Switch.Native_box.t }

let main_hand =
  {
    id = "octopath0.menu.main_hand";
    box = { x = 10; y = 160; w = 70; h = 700 };
  }

let skill_hand =
  {
    id = "octopath0.menu.skill_hand";
    box = { x = 255; y = 180; w = 60; h = 60 };
  }

let item_hand =
  {
    id = "octopath0.menu.item_hand";
    box = { x = 240; y = 180; w = 75; h = 830 };
  }

let card_hand_id = function
  | Party_place.Front -> "octopath0.menu.card_hand.front"
  | Back -> "octopath0.menu.card_hand.back"

let card_hand_box : Party_place.side -> Switch.Native_box.t = function
  | Front -> { x = 1275; y = 90; w = 55; h = 810 }
  | Back -> { x = 1590; y = 90; w = 55; h = 810 }

let sides = [ Party_place.Front; Back ]

let card_hand_size : White_hand.size =
  {
    narrowest = 22.;
    widest = 34.;
    shortest = 15.;
    tallest = 25.;
    least_area = 200.;
  }

let whiter_than = 200

let probes ~names ~picture =
  let find = Screen_template.probe ~names ~picture in
  Screen_text.probe ~picture ~id:title_id title_box
  @ Screen_text.probe ~picture ~id:heading_id heading_box
  @ List.concat_map
      (fun h -> find ~id:h.id Menu_hand h.box)
      [ main_hand; skill_hand; item_hand ]
  @ List.concat_map
      (fun side ->
        White_hand.probe ~picture ~id:(card_hand_id side) ~whiter_than
          card_hand_size (card_hand_box side))
      sides

(* A hand's top in the first row, the rows' pitch, and how far off it may be:
   the hand on a card just picked in the formation rests 18 lower. *)
type rows = { first : float; pitch : float; reach : float; count : int }

let main_rows = { first = 179.; pitch = 69.; reach = 12.; count = 10 }
let card_rows = { first = 159.; pitch = 204.; reach = 26.; count = 4 }
let items_row = 3
let recovery_row = 4
let item_hand_rows = { first = 200.; pitch = 42.; reach = 10.; count = 19 }

(* The first row's name in the bag's list. *)
let item_name_box : Switch.Native_box.t = { x = 330; y = 183; w = 300; h = 46 }
let item_name_id = Printf.sprintf "octopath0.menu.item_name.%d"
let item_name_rows = List.init item_hand_rows.count Fun.id

let item_probes ~picture =
  let dy = int_of_float item_hand_rows.pitch in
  List.concat_map
    (fun row ->
      Screen_text.probe ~picture ~id:(item_name_id row)
        (Switch.Native_box.shifted ~dx:0 ~dy:(row * dy) item_name_box))
    item_name_rows

let row_at rows top =
  let r = Float.round ((top -. rows.first) /. rows.pitch) in
  let off = Float.abs (top -. rows.first -. (r *. rows.pitch)) in
  let row = int_of_float r in
  if off <= rows.reach && row >= 0 && row < rows.count then Some row else None

let hands_on m side =
  List.filter_map
    (fun (_, top) ->
      Option.map (fun row -> { Party_place.row; side }) (row_at card_rows top))
    (White_hand.read m (card_hand_id side))

(* What is read on each page; a page shows nothing of the others'. *)
let nothing_on page =
  {
    page;
    main_row = None;
    healer = None;
    on_first_skill = false;
    card_hands = [];
    healing_tab = false;
    item_row = None;
  }

let hand_row m hand rows =
  Option.bind (Screen_template.top m hand.id) (row_at rows)

let card_hands_of m = List.concat_map (hands_on m) sides

let on_items m page =
  {
    page with
    card_hands = card_hands_of m;
    healing_tab =
      Screen_text.find [ (Game_words.healing_items, true) ] m heading_id
      = Some true;
    item_row = hand_row m item_hand item_hand_rows;
  }

let on_recovery ~party m page =
  {
    page with
    healer = Screen_text.find (Game_words.names party) m heading_id;
    on_first_skill = Screen_template.shows m skill_hand.id;
    card_hands = card_hands_of m;
  }

let read ~party m =
  let page = Screen_text.find pages m title_id in
  let nothing = nothing_on page in
  match page with
  | None -> nothing
  | Some Main -> { nothing with main_row = hand_row m main_hand main_rows }
  | Some Recovery -> on_recovery ~party m nothing
  | Some Formation -> { nothing with card_hands = card_hands_of m }
  | Some Items -> on_items m nothing

let item_rows m =
  if (read ~party:[] m).healing_tab then
    List.filter_map
      (fun row ->
        Screen_text.find Game_words.healing_item_names m (item_name_id row)
        |> Option.join
        |> Option.map (fun item -> (item, row)))
      item_name_rows
  else []
