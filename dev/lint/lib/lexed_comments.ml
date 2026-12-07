type t = { line : int; offset : int; text : string }

let of_lexer (text, (loc : Location.t)) =
  { line = loc.loc_start.pos_lnum; offset = loc.loc_start.pos_cnum; text }

let read text =
  let lexbuf = Lexing.from_string text in
  Lexer.init ();
  let rec drain () =
    match Lexer.token lexbuf with Parser.EOF -> () | _ -> drain ()
  in
  match drain () with
  | () -> List.map of_lexer (Lexer.comments ())
  | exception _ -> []
