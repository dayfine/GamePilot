type obj = (string * Yojson.Safe.t) list

let error format = Printf.ksprintf (fun message -> Error message) format
let ( let* ) = Result.bind
let ( let+ ) read f = Result.map f read

let mapi_list read items =
  let rec go i acc = function
    | [] -> Ok (List.rev acc)
    | item :: rest -> (
        match read i item with
        | Ok value -> go (i + 1) (value :: acc) rest
        | Error _ as failed -> failed)
  in
  go 0 [] items

let map_list read items = mapi_list (fun _ item -> read item) items

let iter_list check items =
  let+ _ = map_list check items in
  ()

let map_option read = function
  | None -> Ok None
  | Some value -> Result.map Option.some (read value)

let item_where where key i = Printf.sprintf "%s%s[%d]." where key i

let as_object where : Yojson.Safe.t -> (obj, string) result = function
  | `Assoc fields -> Ok fields
  | _ -> error "%s is not a JSON object." where

let find key (obj : obj) = List.assoc_opt key obj
let has key obj = Option.is_some (find key obj)

let field ~where key obj =
  match find key obj with
  | Some value -> Ok value
  | None -> error "%s%s is missing." where key

let int ~where key obj =
  let* value = field ~where key obj in
  match value with
  | `Int n -> Ok n
  | _ -> error "%s%s is not an integer." where key

let number_value where : Yojson.Safe.t -> (float, string) result = function
  | `Float n when Float.is_finite n -> Ok n
  | `Int n -> Ok (float_of_int n)
  | _ -> error "%s is not a number." where

let number ~where key obj =
  let* value = field ~where key obj in
  number_value (where ^ key) value

let string ~where key obj =
  let* value = field ~where key obj in
  match value with
  | `String text -> Ok text
  | _ -> error "%s%s is not a string." where key

let string_opt ~where key obj =
  if has key obj then Result.map Option.some (string ~where key obj)
  else Ok None

let bool_or ~where ~default key obj =
  match find key obj with
  | None -> Ok default
  | Some (`Bool b) -> Ok b
  | Some _ -> error "%s%s is not true or false." where key

let list_opt ~where key obj =
  match find key obj with
  | None -> Ok None
  | Some (`List items) -> Ok (Some items)
  | Some _ -> error "%s%s is not an array." where key

let object_opt ~where key obj =
  map_option (as_object (where ^ key)) (find key obj)

let entries ~where key obj =
  let+ fields = object_opt ~where key obj in
  Option.value ~default:[] fields

let records ~where key obj read =
  let read_item i value =
    let item = item_where where key i in
    let item_path = String.sub item 0 (String.length item - 1) in
    let* fields = as_object item_path value in
    read ~where:item fields
  in
  let* items = list_opt ~where key obj in
  mapi_list read_item (Option.value ~default:[] items)

let required_records ~where key obj read =
  let* _ = field ~where key obj in
  records ~where key obj read

let string_item where i : Yojson.Safe.t -> (string, string) result = function
  | `String text -> Ok text
  | _ -> error "%s[%d] is not a string." where i

let strings where : Yojson.Safe.t -> (string list, string) result = function
  | `List items -> mapi_list (string_item where) items
  | _ -> error "%s is not a list of strings." where
