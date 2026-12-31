let glyph_table = "src/games/pokemon/frlg/assets/font_latin_normal.glyphs"
let small_glyph_table = "src/games/pokemon/frlg/assets/font_latin_small.glyphs"
let item_names_eng = "src/games/pokemon/frlg/assets/item_names_eng.txt"
let species_names_eng = "src/games/pokemon/frlg/assets/species_names_eng.txt"

let easy_chat_words_eng =
  "src/games/pokemon/frlg/assets/easy_chat_words_eng.txt"

let tm_hm_moves_eng = "src/games/pokemon/frlg/assets/tm_hm_moves_eng.txt"

let move_names ~language =
  Printf.sprintf "src/games/pokemon/frlg/assets/move_names_%s.txt" language

let strip_cr s =
  let n = String.length s in
  if n > 0 && s.[n - 1] = '\r' then String.sub s 0 (n - 1) else s

let data_lines text =
  String.split_on_char '\n' text
  |> List.map strip_cr
  |> List.filter (fun l -> l <> "" && l.[0] <> '#')

let map_ok f items =
  let rec go acc = function
    | [] -> Ok (List.rev acc)
    | x :: rest -> (
        match f x with Ok v -> go (v :: acc) rest | Error _ as err -> err)
  in
  go [] items

let load parse path = Result.bind (Repo_io.File_io.read path) parse
