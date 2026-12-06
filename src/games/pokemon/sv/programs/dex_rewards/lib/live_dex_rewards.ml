open Sv_readers

let submit cs = ignore (Effects.submit cs : Wire.batch_done)

let claim_screen m : Claim_dex_rewards.screen =
  {
    dex = Pokedex_screen.read m;
    dialog = Dialog_box.read m;
    overworld = Overworld.shown m;
  }

let candy_screen m : Use_exp_candies.screen =
  {
    menu = Menu_rows.read m;
    bag = Bag_screen.read m;
    dialog = Dialog_box.read m;
    yes_no = Yes_no.read m;
    overworld = Overworld.shown m;
  }

let read ~none screen () =
  Option.fold ~none ~some:screen (Switch.Fresh_frame.read ())

let claim ~picture ~log () =
  let steps : Claim_dex_rewards.game_steps =
    {
      read_screen = read ~none:Claim_dex_rewards.nothing claim_screen;
      submit;
      now = Effects.now;
      keep_frame = Effects.save_run_frame;
      log;
    }
  in
  Effects.with_probes
    (Pokedex_screen.probes ~picture
    @ Dialog_box.probes ~picture @ Overworld.probes ~picture)
    (fun () -> Claim_dex_rewards.run steps)

let use_candies ~picture ~log ~slot () =
  let steps : Use_exp_candies.game_steps =
    {
      read_screen = read ~none:Use_exp_candies.nothing candy_screen;
      submit;
      now = Effects.now;
      log;
    }
  in
  Effects.with_probes
    (Menu_rows.probes ~picture @ Bag_screen.probes ~picture
   @ Dialog_box.probes ~picture @ Yes_no.probes ~picture
   @ Overworld.probes ~picture)
    (fun () -> Use_exp_candies.run steps ~slot)
