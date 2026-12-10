module Text = Frlg_text

let load_data path load =
  match Repo_io.Repo_files.locate path with
  | Some file -> load file
  | None -> Menu_input.fail ~repeats:true "no_text_data" (path ^ " not found")

let glyph_table =
  lazy (load_data Text.Data_files.glyph_table Text.Glyph_table.load)

let small_glyph_table =
  lazy (load_data Text.Data_files.small_glyph_table Text.Glyph_table.load)

let item_table =
  lazy (load_data Text.Data_files.item_names_eng Text.Item_names.load)

let move_table =
  lazy
    (load_data
       (Text.Data_files.move_names ~language:"eng")
       Text.Move_names.load)

let glyphs () = Lazy.force glyph_table
let small_glyphs () = Lazy.force small_glyph_table
let item_names () = Lazy.force item_table
let move_names () = Lazy.force move_table

let species_table =
  lazy (load_data Text.Data_files.species_names_eng Text.Species_names.load)

let species_names () = Lazy.force species_table

let tm_table =
  lazy (load_data Text.Data_files.tm_hm_moves_eng Text.Tm_moves.load)

let tm_moves () = Lazy.force tm_table
