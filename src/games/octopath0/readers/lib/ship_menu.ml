type page = Main | Recovery | Formation | Items

type t = {
  page : page option;
  main_row : int option;
  healer : Character.t option;
  on_first_skill : bool;
  card_hands : Party_place.t list;
  healing_tab : bool;
  item_row : int option;
  item_rows : (Healing_item.t * int) list;
}

let title_box : Switch.Native_box.t = { x = 30; y = 10; w = 150; h = 60 }
let healer_box : Switch.Native_box.t = { x = 280; y = 105; w = 150; h = 55 }

let pages =
  [
    (Screen_template.Page_main_menu, Main);
    (Page_recovery, Recovery);
    (Page_formation, Formation);
    (Page_items, Items);
  ]

let tab_box : Switch.Native_box.t = { x = 280; y = 105; w = 150; h = 60 }

let item_names_box : Switch.Native_box.t =
  { x = 325; y = 185; w = 270; h = 820 }

let words (cast : Party_cast.t) =
  List.map (fun (t, _) -> (t, title_box)) pages
  @ List.map
      (fun c -> (Screen_template.Healing_name c, healer_box))
      cast.healers
  @ [ (Screen_template.Items_tab, tab_box) ]
  @ List.map
      (fun i -> (Screen_template.Item_name i, item_names_box))
      Healing_item.all

let id t = "octopath0.menu." ^ Screen_template.file t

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

let probes ~cast ~names ~picture =
  let find = Screen_template.probe ~names ~picture in
  List.concat_map (fun (t, box) -> find ~id:(id t) t box) (words cast)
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

(* The hand rests 6 lower than the names. *)
let item_hand_rows = { first = 200.; pitch = 42.; reach = 10.; count = 19 }
let item_name_rows = { item_hand_rows with first = 194. }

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

let item_row_of m item =
  Option.bind
    (Screen_template.top m (id (Item_name item)))
    (row_at item_name_rows)
  |> Option.map (fun row -> (item, row))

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
    item_rows = [];
  }

let hand_row m hand rows =
  Option.bind (Screen_template.top m hand.id) (row_at rows)

let card_hands_of m = List.concat_map (hands_on m) sides

let on_items m page =
  let healing_tab = Screen_template.shows m (id Items_tab) in
  {
    page with
    card_hands = card_hands_of m;
    healing_tab;
    item_row = hand_row m item_hand item_hand_rows;
    item_rows =
      (if healing_tab then List.filter_map (item_row_of m) Healing_item.all
       else []);
  }

let on_recovery ~(cast : Party_cast.t) m page =
  let named h = Screen_template.shows m (id (Healing_name h)) in
  {
    page with
    healer = List.find_opt named cast.healers;
    on_first_skill = Screen_template.shows m skill_hand.id;
    card_hands = card_hands_of m;
  }

let read ~cast m =
  let shown (t, page) =
    if Screen_template.shows m (id t) then Some page else None
  in
  let page = List.find_map shown pages in
  let nothing = nothing_on page in
  match page with
  | None -> nothing
  | Some Main -> { nothing with main_row = hand_row m main_hand main_rows }
  | Some Recovery -> on_recovery ~cast m nothing
  | Some Formation -> { nothing with card_hands = card_hands_of m }
  | Some Items -> on_items m nothing
