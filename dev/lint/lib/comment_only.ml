let normalize = function
  | Parser.STRING (s, _, delim) -> Parser.STRING (s, Location.none, delim)
  | Parser.QUOTED_STRING_ITEM (a, _, b, _, delim) ->
      Parser.QUOTED_STRING_ITEM (a, Location.none, b, Location.none, delim)
  | Parser.QUOTED_STRING_EXPR (a, _, b, _, delim) ->
      Parser.QUOTED_STRING_EXPR (a, Location.none, b, Location.none, delim)
  | token -> token

let tokenize text =
  let lexbuf = Lexing.from_string text in
  Lexer.init ();
  let rec loop acc =
    match Lexer.token lexbuf with
    | Parser.EOF -> List.rev acc
    | Parser.COMMENT _ | Parser.DOCSTRING _ | Parser.EOL -> loop acc
    | token -> loop (normalize token :: acc)
  in
  match loop [] with
  | tokens -> Some tokens
  | exception (Lexer.Error _ | Failure _) -> None

let equal_code before after =
  match (tokenize before, tokenize after) with
  | Some a, Some b -> a = b
  | _ -> false
