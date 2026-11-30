open Frlg_readers
module Steps = Pc_withdraw_steps

let look = Pc_box_look.look
let describe = Pc_box_look.describe

let rec run ~log steps left =
  if left = 0 then
    Menu_input.fail "pc_withdraw" "not back on the overworld in time"
  else
    let l = look () in
    let steps, p = Steps.next steps l in
    log
      (Printf.sprintf "PC: %s: %s." (describe l)
         (Pc_deposit_steps.press_to_string p));
    match (p, Steps.withdrawn steps) with
    | Done, [] -> Menu_input.fail "pc_withdraw" "done before a withdraw"
    | Done, species -> species
    | Fail why, _ ->
        Menu_input.fail "pc_withdraw"
          (Pc_screen.screen_name l.view.screen ^ ": " ^ why)
    | p, _ ->
        Pc_deposit.press p;
        run ~log steps (left - 1)

let session ~log start n =
  let species =
    Effects.with_probes (Pc_screen.probes @ Pc_box_screen.probes) (fun () ->
        run ~log start (Steps.max_looks n))
  in
  log ("PC: withdrew " ^ String.concat ", " species ^ ".");
  species

let withdraw_all ~log picks =
  session ~log (Steps.start_for_all picks) (List.length picks)
