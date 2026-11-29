module F = Json_field

let ( let* ) = F.( let* )

let known_fields_only ~where allowed (obj : F.obj) =
  match List.find_opt (fun (key, _) -> not (List.mem key allowed)) obj with
  | Some (key, _) -> F.error "%s%s is not a known field." where key
  | None -> Ok ()

let required ~where key obj = Result.map ignore (F.field ~where key obj)

let object_field ~where key obj =
  let* value = F.field ~where key obj in
  F.as_object (where ^ key) value

let optional ~where key obj read =
  F.map_option (fun _ -> read ~where key obj) (F.find key obj)
