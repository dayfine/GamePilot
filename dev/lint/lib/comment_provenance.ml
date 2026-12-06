(* Every comment with the line it starts on, as the compiler's lexer reads
   them; a doc comment's text starts with [*]. *)
let comments text =
  let lexbuf = Lexing.from_string text in
  Lexer.init ();
  let rec drain () =
    match Lexer.token lexbuf with Parser.EOF -> () | _ -> drain ()
  in
  match drain () with
  | () ->
      List.map
        (fun (body, (loc : Location.t)) -> (loc.loc_start.pos_lnum, body))
        (Lexer.comments ())
  | exception _ -> []

let is_digit ch = ch >= '0' && ch <= '9'

let is_word ch =
  is_digit ch || Char.lowercase_ascii ch <> Char.uppercase_ascii ch

(* [d] stands for any digit, every other character for itself. *)
let date_shape = "20dd-dd-dd"

let fits_shape text i j =
  match date_shape.[j] with
  | 'd' -> is_digit text.[i + j]
  | ch -> text.[i + j] = ch

let date_at text i =
  let n = String.length date_shape in
  let free_before () =
    i = 0 || not (is_digit text.[i - 1] || text.[i - 1] = '"')
  in
  let free_after () =
    i + n = String.length text || not (is_digit text.[i + n])
  in
  i + n <= String.length text
  && List.for_all (fits_shape text i) (List.init n Fun.id)
  && free_before () && free_after ()

let rec first_date text i =
  if i >= String.length text then None
  else if date_at text i then
    Some (String.sub text i (String.length date_shape))
  else first_date text (i + 1)

(* Runs of blanks and line breaks as one space, so a phrase split over two
   lines is still found. *)
let one_line text =
  String.split_on_char '\n' text
  |> List.concat_map (String.split_on_char ' ')
  |> List.filter (fun w -> w <> "")
  |> String.concat " "

let phrase_at text i phrase =
  let n = String.length phrase in
  i + n <= String.length text
  && String.sub text i n = phrase
  && (i = 0 || not (is_word text.[i - 1]))
  && (i + n = String.length text || not (is_word text.[i + n]))

let has_phrase text phrase =
  List.exists
    (fun i -> phrase_at text i phrase)
    (List.init (String.length text) Fun.id)

let leak (c : Config.t) body =
  let text = one_line body in
  match first_date text 0 with
  | Some date -> Some date
  | None -> List.find_opt (has_phrase text) c.provenance_phrases

let provenance_finding ~path ~line found =
  Finding.error ~check:"comment_provenance" ~path ~line
    (Printf.sprintf
       "the comment says '%s': say what the code does and why; when, where and \
        by whom it was found goes in the commit, the PR or the run record \
        (R32)"
       found)

let doc_lines body =
  String.split_on_char '\n' body
  |> List.filter (fun l -> String.trim l <> "")
  |> List.length

let length_finding ~path ~line ~limit n =
  Finding.advisory ~check:"doc_comment_length" ~path ~line
    (Printf.sprintf
       "doc comment of %d lines (advisory above %d): keep what the thing does \
        and why (R32)"
       n limit)

let length_findings (c : Config.t) ~path ~line body =
  let n = doc_lines body and limit = c.doc_comment_lines_advisory in
  if String.starts_with ~prefix:"*" body && n > limit then
    [ length_finding ~path ~line ~limit n ]
  else []

let comment_findings c ~path (line, body) =
  Option.to_list (Option.map (provenance_finding ~path ~line) (leak c body))
  @ length_findings c ~path ~line body

let check (c : Config.t) ~path text =
  if not (Source_tree.under_comment_provenance_root c path) then []
  else List.concat_map (comment_findings c ~path) (comments text)
