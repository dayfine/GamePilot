module W = Pc_box_walk

type t = { row : int; label : string option }

type answer =
  | Open_summary
  | Press_down
  | Unread
  | Not_shown
  | Refused of string

let move_row = "MOVE"
let summary_row = "SUMMARY"

(* A box Pokémon's menu in MOVE is MOVE, SUMMARY, WITHDRAW, MARK, RELEASE,
   CANCEL (pokemon_storage_system_data.c, [SetMenuTextsForMon]). *)
let on_row ~menu_looks { row; label } =
  match label with
  | Some s when row = 1 && s = summary_row -> Open_summary
  | Some s when row = 0 && s = move_row -> Press_down
  | Some _ -> Refused "the Pokemon's menu is not on SUMMARY"
  | None when menu_looks + 1 < W.menu_reads -> Unread
  | None -> Refused "the Pokemon's menu did not read"

let answer ~menu_looks ~waits menu (screen : Frlg_readers.Pc_screen.screen) =
  match (menu, screen) with
  | Some m, _ -> on_row ~menu_looks m
  | None, Text -> Refused "a message instead of the Pokemon's menu"
  | None, _ when waits + 1 >= Box_census_budget.max_menu_waits ->
      Refused "the Pokemon's menu did not show"
  | None, _ -> Not_shown
