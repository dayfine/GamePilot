open Json_fields

type json = Yojson.Safe.t
type record = Frames | No_record | On_input
type t = { folder : string; checkpoint : string; record : record }

let what = "hello.params.run"

let record_names =
  [ ("frames", Frames); ("none", No_record); ("on_input", On_input) ]

let record_of_name name =
  match List.assoc_opt name record_names with
  | Some r -> Ok r
  | None -> error "%s.record: unknown %S" what name

let name_of_record r = fst (List.find (fun (_, r') -> r' = r) record_names)

let of_json j =
  let* folder = string_field what "folder" j in
  let* checkpoint = string_field what "checkpoint" j in
  let* record = string_field what "record" j in
  let+ record = record_of_name record in
  { folder; checkpoint; record }

let to_json { folder; checkpoint; record } =
  `Assoc
    [
      ("folder", `String folder);
      ("checkpoint", `String checkpoint);
      ("record", `String (name_of_record record));
    ]
