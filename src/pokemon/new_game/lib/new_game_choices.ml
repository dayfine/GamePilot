type 'language t = { language : 'language; look : int; name : string }

(* UTF-8 character count: bytes that are not continuation bytes (10xxxxxx). *)
let continuation_mask = 0xC0
let continuation = 0x80

let utf8_length name =
  String.fold_left
    (fun n ch ->
      if Char.code ch land continuation_mask = continuation then n else n + 1)
    0 name

let look_problem ~looks look =
  if look < 1 || look > looks then
    Some (Printf.sprintf "look %d is not 1 to %d" look looks)
  else None

let name_problem ~limit name =
  let missing = Switch.Keyboard_typing.missing name in
  let len = utf8_length name in
  if name = "" then Some "the name is empty"
  else if missing <> "" then
    Some
      (Printf.sprintf "the keyboard's first page has no key for \"%s\"" missing)
  else if len > limit then
    Some
      (Printf.sprintf "the name \"%s\" has %d characters, over %d" name len
         limit)
  else None

let over (given : 'language New_game_args.t) c =
  {
    language = Option.value given.language ~default:c.language;
    look = Option.value given.look ~default:c.look;
    name = Option.value given.name ~default:c.name;
  }

let over_options ~of_tag options c =
  Result.map
    (fun given -> over given c)
    (New_game_args.of_run_options ~of_tag options)

let of_args ~language ~default args =
  Result.map
    (fun given -> over given default)
    (New_game_args.of_args ~language args)

let describe ~tag c =
  Printf.sprintf "%s, look %d, \"%s\"" (tag c.language) c.look c.name
