type pixel = Background | Text | Shadow
type glyph = { width : int; rows : pixel array array }
type t = (Uchar.t, glyph) Hashtbl.t

let ( let* ) = Result.bind

let pixel_of_char = function
  | '.' -> Ok Background
  | '#' -> Ok Text
  | 's' -> Ok Shadow
  | c -> Error (Printf.sprintf "glyph pixel %C" c)

let row_of_string width s =
  if String.length s <> width then Error ("glyph row " ^ s)
  else
    let rec go i acc =
      if i < 0 then Ok (Array.of_list acc)
      else
        let* p = pixel_of_char s.[i] in
        go (i - 1) (p :: acc)
    in
    go (width - 1) []

let glyph_of_fields width rows =
  let* rows =
    Data_files.map_ok (row_of_string width) (String.split_on_char '/' rows)
  in
  Ok { width; rows = Array.of_list rows }

let entry line =
  match String.split_on_char ' ' line with
  | [ _code; width; codepoint; rows ] -> (
      match (int_of_string_opt ("0x" ^ codepoint), int_of_string_opt width) with
      | Some cp, Some w when Uchar.is_valid cp && w >= 0 ->
          let* g = glyph_of_fields w rows in
          Ok (Uchar.of_int cp, g)
      | _ -> Error ("glyph line " ^ line))
  | _ -> Error ("glyph line " ^ line)

let expected_glyphs = 256

let heights table =
  Hashtbl.fold (fun _ g acc -> Array.length g.rows :: acc) table []
  |> List.sort_uniq compare

let of_string text =
  let* entries = Data_files.map_ok entry (Data_files.data_lines text) in
  let table = Hashtbl.create expected_glyphs in
  List.iter
    (fun (char, glyph) ->
      if not (Hashtbl.mem table char) then Hashtbl.replace table char glyph)
    entries;
  match heights table with
  | [] | [ _ ] -> Ok table
  | _ -> Error "glyph heights differ"

let load = Data_files.load of_string
let find = Hashtbl.find_opt
