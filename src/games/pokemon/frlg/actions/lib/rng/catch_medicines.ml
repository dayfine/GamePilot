module J = Json_field
module Text = Frlg_text

let ( let* ) = Result.bind
let default = [ "full-restore"; "max-potion" ]

(* The Items pocket's names, when the repo's file is found from here. *)
let items_pocket () =
  Option.map
    (fun file -> Text.Item_names.in_pocket (Text.Item_names.load file) Items)
    (Repo_io.Repo_files.locate Text.Data_files.item_names_eng)

let check_name ~where names slug =
  match names with
  | Some names when Option.is_none (Bag_items.display_name names slug) ->
      J.error "%smedicines: %s is no Items-pocket item" where slug
  | Some _ | None -> Ok slug

let name ~where names : Yojson.Safe.t -> (string, string) result = function
  | `String slug -> check_name ~where names slug
  | _ -> J.error "%smedicines: an entry is not a string" where

let rec names_of ~where names = function
  | [] -> Ok []
  | entry :: rest ->
      let* slug = name ~where names entry in
      let* others = names_of ~where names rest in
      Ok (slug :: others)

let of_args ~where args =
  let* listed = J.list_opt ~where "medicines" args in
  match listed with
  | None -> Ok default
  | Some entries -> names_of ~where (items_pocket ()) entries
