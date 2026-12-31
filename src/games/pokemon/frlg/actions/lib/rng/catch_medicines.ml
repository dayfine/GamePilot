module J = Json_field
module Text = Frlg_text

let ( let* ) = Result.bind
let default = [ "full-restore"; "max-potion" ]
let default_revives = [ "max-revive"; "revive" ]

let default_status_cures =
  [ "parlyz-heal"; "awakening"; "full-heal"; "full-restore" ]

(* The Items pocket's names, when the repo's file is found from here. *)
let items_pocket () =
  Option.bind (Repo_io.Repo_files.locate Text.Data_files.item_names_eng)
    (fun file ->
      Result.to_option (Text.Item_names.load file)
      |> Option.map (fun items -> Text.Item_names.in_pocket items Items))

let check_name ~where ~key names slug =
  match names with
  | Some names when Option.is_none (Bag_items.display_name names slug) ->
      J.error "%s%s: %s is no Items-pocket item" where key slug
  | Some _ | None -> Ok slug

let name ~where ~key names : Yojson.Safe.t -> (string, string) result = function
  | `String slug -> check_name ~where ~key names slug
  | _ -> J.error "%s%s: an entry is not a string" where key

let rec names_of ~where ~key names = function
  | [] -> Ok []
  | entry :: rest ->
      let* slug = name ~where ~key names entry in
      let* others = names_of ~where ~key names rest in
      Ok (slug :: others)

let listed ~where ~key ~default args =
  let* listed = J.list_opt ~where key args in
  match listed with
  | None -> Ok default
  | Some entries -> names_of ~where ~key (items_pocket ()) entries

let of_args ~where args = listed ~where ~key:"medicines" ~default args

let revives_of_args ~where args =
  listed ~where ~key:"revives" ~default:default_revives args

let status_cures_of_args ~where args =
  listed ~where ~key:"status_cures" ~default:default_status_cures args

let bag_of_args ~where args : (Catch_policies.bag, string) result =
  let* medicines = of_args ~where args in
  let* status_cures = status_cures_of_args ~where args in
  let* revives = revives_of_args ~where args in
  Ok Catch_policies.{ medicines; status_cures; revives }
