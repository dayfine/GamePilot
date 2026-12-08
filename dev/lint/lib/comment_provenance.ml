let is_digit ch = ch >= '0' && ch <= '9'
let is_lower ch = ch >= 'a' && ch <= 'z'

let is_word ch =
  is_digit ch || Char.lowercase_ascii ch <> Char.uppercase_ascii ch

(* [d] stands for any digit, [a] for a lowercase letter, every other character
   for itself. *)
let date_shape = "20dd-dd-dd"
let slug_shape = "dd.dd-a"

let fits_shape shape text i j =
  match shape.[j] with
  | 'd' -> is_digit text.[i + j]
  | 'a' -> is_lower text.[i + j]
  | ch -> text.[i + j] = ch

let matches_shape shape text i =
  let n = String.length shape in
  i + n <= String.length text
  && List.for_all (fits_shape shape text i) (List.init n Fun.id)

let is_prefix_at ~prefix text i =
  let n = String.length prefix in
  i + n <= String.length text && String.sub text i n = prefix

let rec skip_digits text i =
  if i < String.length text && is_digit text.[i] then skip_digits text (i + 1)
  else i

let rec find_from f text i =
  if i >= String.length text then None
  else
    match f text i with Some _ as hit -> hit | None -> find_from f text (i + 1)

let date_at text i =
  let n = String.length date_shape in
  let free_before () =
    i = 0 || not (is_digit text.[i - 1] || text.[i - 1] = '"')
  in
  let free_after () =
    i + n = String.length text || not (is_digit text.[i + n])
  in
  if matches_shape date_shape text i && free_before () && free_after () then
    Some (String.sub text i n)
  else None

(* Runs of blanks and line breaks as one space, so a phrase split over two
   lines is still found. *)
let one_line text =
  String.split_on_char '\n' text
  |> List.concat_map (String.split_on_char ' ')
  |> List.filter (fun w -> w <> "")
  |> String.concat " "

let phrase_at text i phrase =
  let n = String.length phrase in
  let free_before () =
    i = 0 || (not (is_word phrase.[0])) || not (is_word text.[i - 1])
  in
  let free_after () =
    i + n = String.length text
    || (not (is_word phrase.[n - 1]))
    || not (is_word text.[i + n])
  in
  n > 0 && is_prefix_at ~prefix:phrase text i && free_before () && free_after ()

let has_phrase text phrase =
  List.exists
    (fun i -> phrase_at text i phrase)
    (List.init (String.length text) Fun.id)

let leak (c : Config.t) body =
  let text = one_line body in
  match find_from date_at text 0 with
  | Some date -> Some date
  | None -> List.find_opt (has_phrase text) c.provenance_phrases

let rec skip_spaces_back text i =
  if i >= 0 && text.[i] = ' ' then skip_spaces_back text (i - 1) else i

let rec skip_paren_back text i =
  if i < 0 then -1
  else if text.[i] = '(' then i - 1
  else skip_paren_back text (i - 1)

let ends_with_todo text i =
  i >= 3
  && String.sub text (i - 3) 4 = "TODO"
  && (i = 3 || not (is_word text.[i - 4]))

let preceded_by_todo text i =
  let j = skip_spaces_back text (i - 1) in
  let j =
    if j >= 0 && text.[j] = ':' then skip_spaces_back text (j - 1) else j
  in
  let j =
    if j >= 0 && text.[j] = ')' then
      skip_spaces_back text (skip_paren_back text (j - 1))
    else j
  in
  ends_with_todo text j

let pr_ref_at text i =
  let free_before = i = 0 || not (is_word text.[i - 1]) in
  let j = skip_digits text (i + 4) in
  let free_after = j >= String.length text || not (is_word text.[j]) in
  if
    free_before && is_prefix_at ~prefix:"PR #" text i && j > i + 4 && free_after
  then Some (String.sub text i (j - i))
  else None

let issue_ref_at text i =
  let j = skip_digits text (i + 2) in
  let closes = j > i + 2 && j < String.length text && text.[j] = ')' in
  if is_prefix_at ~prefix:"(#" text i && closes && not (preceded_by_todo text i)
  then Some (String.sub text i (j - i + 1))
  else None

let pass_suffix text k =
  let match_word w =
    let end_i = k + String.length w in
    is_prefix_at ~prefix:w text k
    && (end_i = String.length text || not (is_word text.[end_i]))
  in
  List.find_opt match_word [ " passes"; " runs" ]

let pass_count_at text i =
  let free_before = i = 0 || not (is_word text.[i - 1]) in
  let j = skip_digits text i in
  let has_slash = j > i && j < String.length text && text.[j] = '/' in
  let k = skip_digits text (j + 1) in
  if free_before && has_slash && k > j + 1 then
    pass_suffix text k
    |> Option.map (fun w -> String.sub text i (k + String.length w - i))
  else None

let rec skip_slug text i =
  if
    i < String.length text
    && (is_lower text.[i] || is_digit text.[i] || text.[i] = '-')
  then skip_slug text (i + 1)
  else i

let slug_at text i =
  let free_before = i = 0 || not (is_word text.[i - 1]) in
  if free_before && matches_shape slug_shape text i then
    let j = skip_slug text (i + String.length slug_shape) in
    Some (String.sub text i (j - i))
  else None

type hygiene_rule = Provenance | Changelog | Lab_script

let r32_phrases = [ "measured on"; "console run" ]

let r34_phrases =
  [ "no longer"; "used to"; "anymore"; "previously"; "before #" ]

let r9_phrases = [ "plza_claim_and_bank"; "delete_save.sh"; "bdsplab" ]

let diff_leak body =
  let text = one_line body in
  let lower = String.lowercase_ascii text in
  let phrase rule ps () =
    List.find_opt (has_phrase lower) ps |> Option.map (fun s -> (rule, s))
  in
  let scan rule f src () =
    find_from f src 0 |> Option.map (fun s -> (rule, s))
  in
  List.find_map
    (fun f -> f ())
    [
      scan Provenance pr_ref_at text;
      scan Provenance issue_ref_at text;
      scan Provenance pass_count_at lower;
      scan Provenance slug_at text;
      phrase Provenance r32_phrases;
      phrase Changelog r34_phrases;
      phrase Lab_script r9_phrases;
    ]

let finding_of ~path ~line (rule, found) =
  let reason =
    match rule with
    | Provenance ->
        "say what the code does and why; when, where and by whom it was found \
         goes in the commit, the PR or the run record (R32)"
    | Changelog ->
        "describe what the code does, not how it changed from an older version \
         (R34)"
    | Lab_script -> "never refer to retired lab scripts in source comments (R9)"
  in
  Finding.error ~check:"comment_provenance" ~path ~line
    (Printf.sprintf "the comment says '%s': %s" found reason)

let is_touched changed ~path (comment : Lexed_comments.t) =
  let breaks = List.length (String.split_on_char '\n' comment.text) - 1 in
  Changed_lines.touches changed ~path ~first:comment.line
    ~last:(comment.line + breaks)

let comment_findings c ~changed ~path (comment : Lexed_comments.t) =
  let hit =
    match leak c comment.text with
    | Some found -> Some (Provenance, found)
    | None when is_touched changed ~path comment -> diff_leak comment.text
    | None -> None
  in
  hit |> Option.map (finding_of ~path ~line:comment.line) |> Option.to_list

let check ?(changed = Changed_lines.all) (c : Config.t) ~path text =
  if not (Source_tree.under_comment_provenance_root c path) then []
  else
    List.concat_map
      (comment_findings c ~changed ~path)
      (Lexed_comments.read text)
