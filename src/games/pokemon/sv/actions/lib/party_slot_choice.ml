let key = "slot"
let party_size = 6

let decl : Run_options.declared =
  {
    key;
    value = Int_range (1, party_size);
    presence = Default "1";
    doc = "the party slot the items go to (1 when not given)";
  }

let of_options options =
  match Run_options.int options key with
  | Some slot -> Ok slot
  | None -> Error "--options slot: not given"
