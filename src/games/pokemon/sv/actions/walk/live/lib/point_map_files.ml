open Json_field

type map = {
  place : Sv_place.Place_maps.map;
  source : string;
  points : string;
  descriptors : string;
}

type t = { id : string; focal : float; maps : map list }

let index_file = "maps.json"
let point_bytes = 12
let descriptor_bytes = 128
let file folder name = Repo_io.File_io.read (Filename.concat folder name)

let checked_bytes ~where points descriptors =
  let count = String.length points / point_bytes in
  if
    count = 0
    || String.length points <> count * point_bytes
    || String.length descriptors <> count * descriptor_bytes
  then
    error "%s%d bytes of points and %d of descriptors are no map." where
      (String.length points)
      (String.length descriptors)
  else Ok ()

let known_fields ~where fields known =
  iter_list
    (fun (key, _) ->
      if List.mem key known then Ok ()
      else error "%s%s is not a field." where key)
    fields

let map_of_json folder ~where json =
  let* fields = as_object where json in
  let* () =
    known_fields ~where fields
      [ "name"; "source"; "right"; "ahead"; "turn"; "tilt" ]
  in
  let* name = string ~where "name" fields in
  let* source = string ~where "source" fields in
  let* x = number ~where "right" fields in
  let* y = number ~where "ahead" fields in
  let* heading = number ~where "turn" fields in
  let* tilt = number ~where "tilt" fields in
  let* points = file folder (name ^ ".points") in
  let* descriptors = file folder (name ^ ".descriptors") in
  let+ () = checked_bytes ~where points descriptors in
  let stand : Sv_place.Point_map_place.stand =
    { player = { x; y; heading }; tilt }
  in
  { place = { name; stand }; source; points; descriptors }

let distinct ~where maps =
  let names = List.map (fun m -> m.place.Sv_place.Place_maps.name) maps in
  if List.length (List.sort_uniq String.compare names) = List.length names then
    Ok ()
  else error "%smaps names a map twice." where

(* The digest of each file's digest, so bytes that move from one file to the next
   change it. *)
let id_of ~index maps =
  let files =
    index :: List.concat_map (fun map -> [ map.points; map.descriptors ]) maps
  in
  String.concat "" (List.map Digest.string files)
  |> Digest.string |> Digest.to_hex

let of_json folder ~where ~index json =
  let* fields = as_object where json in
  let* () = known_fields ~where fields [ "focal"; "maps" ] in
  let* focal = number ~where "focal" fields in
  let* items = list_opt ~where "maps" fields in
  let* maps =
    mapi_list
      (fun i -> map_of_json folder ~where:(item_where where "maps" i))
      (Option.value items ~default:[])
  in
  let* () = distinct ~where maps in
  if maps = [] then error "%smaps names no map." where
  else Ok { id = id_of ~index maps; focal; maps }

let read folder =
  let where = index_file ^ ": " in
  let* index = file folder index_file in
  let* json =
    Repo_io.Json_file.of_string index |> Result.map_error (fun e -> where ^ e)
  in
  of_json folder ~where ~index json
