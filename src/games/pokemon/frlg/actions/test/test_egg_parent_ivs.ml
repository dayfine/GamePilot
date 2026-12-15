(* Egg_parent_ivs: the fork's PARENT_IVS rows as plan args, both or neither,
   each IV 0 to 31. *)

open Frlg_actions

let check name ok =
  if not ok then (
    Printf.eprintf "FAIL %s\n%!" name;
    exit 1)

let decode json =
  Egg_parent_ivs.decode ~where:""
    (Result.get_ok (Json_field.as_object "" (Yojson.Safe.from_string json)))

let a = {|"parent_a_ivs": [31, 30, 29, 28, 27, 26]|}
let b = {|"parent_b_ivs": [0, 1, 2, 3, 4, 5]|}

let () =
  (match decode (Printf.sprintf "{%s, %s}" a b) with
  | Ok (Some p) ->
      check "parent A" (p.parent_a.hp = 31 && p.parent_a.speed = 26);
      check "parent B" (p.parent_b.attack = 1 && p.parent_b.spdef = 4)
  | _ -> check "parents decode" false);
  check "neither: no parents" (decode "{}" = Ok None);
  check "one alone" (Result.is_error (decode (Printf.sprintf "{%s}" a)));
  check "IV over 31"
    (Result.is_error
       (decode (Printf.sprintf {|{"parent_a_ivs": [32, 0, 0, 0, 0, 0], %s}|} b)));
  check "five IVs"
    (Result.is_error
       (decode (Printf.sprintf {|{"parent_a_ivs": [1, 2, 3, 4, 5], %s}|} b)));
  (match
     Egg_rng_plan.decode ~default_frame_model:"switch"
       ~fallback:{ tid = Some 1; sid = Some 2 }
       (Result.get_ok
          (Json_field.as_object ""
             (Yojson.Safe.from_string
                (Printf.sprintf {|{"phase": "held", %s, %s}|} a b))))
   with
  | Ok plan -> check "plan carries them" (plan.parents <> None)
  | Error _ -> check "plan decodes" false);
  print_endline "test_egg_parent_ivs: ok"
