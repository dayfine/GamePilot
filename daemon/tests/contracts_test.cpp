// Every protocol/v1 golden file parses with the daemon's JSON layer; requests
// decode into the daemon's structs; the daemon's encoders reproduce the golden
// results and notifications.

#include <array>
#include <cmath>
#include <cstdint>
#include <map>
#include <opencv2/core.hpp>
#include <optional>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "Common/Cpp/Filesystem/Filesystem.h"
#include "check.h"
#include "point_map_store.h"
#include "probe_evaluation.h"
#include "rpc.h"
#include "sent_results.h"
#include "template_store.h"

namespace pa = PokemonAutomation;
using namespace gamepilot;

namespace {

std::map<std::string, pa::JsonValue> load_contracts() {
  std::map<std::string, pa::JsonValue> files;
  const pa::Filesystem::Path dir(GAMEPILOT_CONTRACTS_DIR);
  for (const auto& path : pa::Filesystem::list_directory(dir)) {
    const std::string name = path.filename().string();
    if (!name.ends_with(".json")) {
      continue;
    }
    const std::string text = pa::file_to_string(path.string());
    try {
      files.emplace(name, parse_message(text));
    } catch (const RpcError&) {
      std::fprintf(stderr, "does not parse: %s\n", name.c_str());
      CHECK(false);
    }
  }
  return files;
}

pa::JsonObject result_of(const pa::JsonValue& message) {
  return message.to_object()->get_object_throw("result").clone();
}

void check_requests(const std::map<std::string, pa::JsonValue>& files) {
  const Request hello = decode_request(files.at("01-hello.request.json"));
  CHECK(hello.method == "hello" && hello.has_id);
  CHECK(decode_hello(hello.params).protocol == 1);
  CHECK(decode_hello(hello.params).client == "gamepilot-programs/0.1");

  const Request load = decode_request(files.at("03-load_state.request.json"));
  CHECK(load.method == "backend.load_state");
  CHECK(decode_load_state(load.params).path.ends_with("overworld.ss"));

  const Request reset = decode_request(files.at("53-reset.request.json"));
  CHECK(reset.method == "backend.reset" && reset.has_id);
  decode_reset(reset.params);

  const Request save_state =
      decode_request(files.at("24-save_state.request.json"));
  CHECK(save_state.method == "backend.save_state");
  CHECK(decode_save(save_state.params).path.ends_with("mg-02.start.ss"));
  const Request save_frame =
      decode_request(files.at("26-save_frame.request.json"));
  CHECK(save_frame.method == "backend.save_frame");
  CHECK(decode_save(save_frame.params).path.ends_with("failure.png"));

  const Request subscribe =
      decode_request(files.at("05-subscribe.request.json"));
  const SubscribeParams probes = decode_subscribe(subscribe.params);
  CHECK(probes.probes.size() == 1);
  CHECK(probes.probes[0].id == "menu_panel");
  CHECK(probes.probes[0].kind == kColorStatsKind);
  CHECK(probes.probes[0].box.x == 0.7 && probes.probes[0].box.h == 0.5);
  CHECK(probes.probes[0].delivery == "every");

  const Request templated =
      decode_request(files.at("17-subscribe.template_match.request.json"));
  const SubscribeParams cursor = decode_subscribe(templated.params);
  CHECK(cursor.probes.size() == 2);
  CHECK(cursor.probes[0].kind == kTemplateMatchKind);
  CHECK(cursor.probes[0].delivery == "latest");
  CHECK(cursor.probes[0].template_hash ==
        *result_of(files.at("16-upload_template.response.json"))
             .get_string("template"));
  CHECK(!cursor.probes[0].ink);
  CHECK(cursor.probes[1].ink &&
        cursor.probes[1].ink->max ==
            (std::array<std::uint8_t, 3>{144, 144, 255}));
  CHECK(!cursor.probes[1].skip_seams);

  const SubscribeParams title = decode_subscribe(
      decode_request(files.at("55-subscribe.skip_seams.request.json")).params);
  CHECK(title.probes.size() == 1);
  CHECK(title.probes[0].ink && title.probes[0].skip_seams);

  const SubscribeParams ncc = decode_subscribe(
      decode_request(files.at("56-subscribe.template_ncc.request.json"))
          .params);
  CHECK(ncc.probes.size() == 1);
  CHECK(ncc.probes[0].kind == kTemplateNccKind &&
        ncc.probes[0].delivery == "every" &&
        ncc.probes[0].template_hash.size() == 64 && !ncc.probes[0].ink &&
        !ncc.probes[0].skip_seams && ncc.probes[0].template_scale == 1.0);

  const SubscribeParams scaled = decode_subscribe(
      decode_request(files.at("75-subscribe.template_ncc.scale.request.json"))
          .params);
  CHECK(scaled.probes.size() == 1);
  CHECK(scaled.probes[0].kind == kTemplateNccKind &&
        scaled.probes[0].delivery == "latest" &&
        scaled.probes[0].template_scale == 0.85);

  const SubscribeParams gray = decode_subscribe(
      decode_request(files.at("63-subscribe.gray_pixels.request.json"))
          .params);
  CHECK(gray.probes.size() == 1);
  CHECK(gray.probes[0].kind == kGrayPixelsKind &&
        gray.probes[0].delivery == "every" &&
        gray.probes[0].template_hash.empty() &&
        gray.probes[0].pixels_scale == 1.0);

  const SubscribeParams band = decode_subscribe(
      decode_request(files.at("79-subscribe.gray_pixels.scale.request.json"))
          .params);
  CHECK(band.probes.size() == 1);
  CHECK(band.probes[0].kind == kGrayPixelsKind &&
        band.probes[0].pixels_scale == 0.0833);

  const SubscribeParams flow = decode_subscribe(
      decode_request(files.at("68-subscribe.motion_flow.request.json"))
          .params);
  CHECK(flow.probes.size() == 2);
  if (flow.probes.size() == 2) {
    CHECK(flow.probes[0].kind == kMotionFlowKind &&
          flow.probes[0].delivery == "latest" &&
          flow.probes[0].motion_flow.scale == 0.25 &&
          flow.probes[0].motion_flow.grid.cols == 2 &&
          flow.probes[0].motion_flow.grid.rows == 2 &&
          flow.probes[0].motion_flow.min_dt_ms == 0.0 &&
          !flow.probes[0].motion_flow.include_cells);
    CHECK(flow.probes[1].kind == kMotionFlowKind &&
          flow.probes[1].delivery == "every" &&
          flow.probes[1].motion_flow.scale == 0.25 &&
          flow.probes[1].motion_flow.grid.cols == 2 &&
          flow.probes[1].motion_flow.grid.rows == 1 &&
          flow.probes[1].motion_flow.min_dt_ms == 60.0 &&
          flow.probes[1].motion_flow.include_cells);
  }

  const SubscribeParams keyframe = decode_subscribe(
      decode_request(files.at("77-subscribe.keyframe_match.request.json"))
          .params);
  CHECK(keyframe.probes.size() == 1);
  if (keyframe.probes.size() == 1) {
    const KeyframeSpec& spec = keyframe.probes[0].keyframe;
    CHECK(keyframe.probes[0].kind == kKeyframeMatchKind &&
          spec.references.size() == 2 && spec.exclude.size() == 2 &&
          spec.exclude[1].x == 0.78125 && spec.work_width == 640 &&
          spec.features == 1500 && spec.ratio == 0.75 &&
          spec.ransac_px == 6.0 && spec.min_dt_ms == 200.0);
  }

  const SubscribeParams placed = decode_subscribe(
      decode_request(files.at("82-subscribe.camera_place.request.json"))
          .params);
  CHECK(placed.probes.size() == 1);
  if (placed.probes.size() == 1) {
    const CameraPlaceSpec& spec = placed.probes[0].camera_place;
    CHECK(placed.probes[0].kind == kCameraPlaceKind && spec.maps.size() == 2 &&
          spec.exclude.size() == 1 && spec.exclude[0].y == 0.375 &&
          spec.focal == 0.65625 && spec.work_width == 640 &&
          spec.features == 2500 && spec.contrast == 0.008 &&
          spec.edge == 15.0 && spec.clahe == 3.5 && spec.ratio == 0.85 &&
          spec.ransac_px == 8.0 &&
          spec.guide_px == (std::vector<double>{14, 7, 4}) &&
          spec.guide_distance == 330.0 && spec.inlier_px == 3.0 &&
          spec.min_dt_ms == 250.0);
  }

  const SubscribeParams moving = decode_subscribe(
      decode_request(files.at("91-subscribe.pixel_shifts.request.json"))
          .params);
  CHECK(moving.probes.size() == 1);
  if (moving.probes.size() == 1) {
    const PixelShiftsProbeSpec& spec = moving.probes[0].pixel_shifts;
    CHECK(moving.probes[0].kind == kPixelShiftsKind && spec.work_width == 320 &&
          spec.min_dt_ms == 200.0 && spec.shifts.step == 4 &&
          spec.shifts.focal == 0.65625 && spec.shifts.planes.size() == 1 &&
          spec.shifts.planes[0].up == cv::Vec3d(0, -0.93969, -0.34202) &&
          spec.shifts.planes[0].move_per_s == cv::Vec3d(0, -0.82941, 2.27877));
  }

  const Request unsubscribe =
      decode_request(files.at("21-unsubscribe.request.json"));
  CHECK(unsubscribe.method == "unsubscribe");
  CHECK(decode_unsubscribe(unsubscribe.params).ids ==
        (std::vector<std::string>{"bag.1/TM CASE", "gone"}));

  const Request counted =
      decode_request(files.at("19-subscribe.color_count.request.json"));
  const SubscribeParams arrow = decode_subscribe(counted.params);
  CHECK(arrow.probes.size() == 2);
  CHECK(arrow.probes[0].kind == kColorCountKind);
  CHECK(arrow.probes[1].box.y == 0.84375);
  CHECK(arrow.probes[1].color_range.min ==
        (std::array<std::uint8_t, 3>{160, 0, 0}));
  CHECK(arrow.probes[1].color_range.max ==
        (std::array<std::uint8_t, 3>{255, 120, 120}));

  const SubscribeParams shares_and_blobs = decode_subscribe(
      decode_request(files.at("46-subscribe.line_shares_find.request.json"))
          .params);
  CHECK(shares_and_blobs.probes.size() == 3);
  const ProbeSpec& glyph = shares_and_blobs.probes[0];
  CHECK(glyph.kind == kLineSharesKind && glyph.pixel_test.size() == 3);
  CHECK(glyph.pixel_test[2].weights == (std::array<int, 3>{-1, 0, 1}) &&
        glyph.pixel_test[2].op == ChannelComparison::Op::kGreater &&
        glyph.pixel_test[2].value == 60);
  const ProbeSpec& chevron = shares_and_blobs.probes[1];
  CHECK(chevron.kind == kFindKind && chevron.find);
  if (chevron.find) {
    CHECK(chevron.find->filters.size() == 2);
    CHECK(chevron.find->filters[0].min ==
          (std::array<std::uint8_t, 3>{235, 235, 220}));
    CHECK(chevron.find->min_area == 1 && !chevron.find->max_area);
    CHECK(chevron.find->min_size == (std::array<double, 2>{26, 15}));
    CHECK(chevron.find->max_size == (std::array<double, 2>{40, 24}));
    CHECK(chevron.find->margin == 4.0);
    CHECK(chevron.find->template_hash.empty() &&
          chevron.find->shape_hash.size() == 64);
  }
  const ProbeSpec& choice = shares_and_blobs.probes[2];
  CHECK(choice.find && choice.find->max_area == 5000.0 &&
        choice.find->template_hash.size() == 64 &&
        choice.find->shape_hash.empty() && !choice.find->margin);
  CHECK(!chevron.find || !chevron.find->masked);

  // v1.15: a find scored with the pixels outside its filter black.
  const SubscribeParams masked = decode_subscribe(
      decode_request(files.at("49-subscribe.find_masked.request.json")).params);
  CHECK(masked.probes.size() == 1 && masked.probes[0].find &&
        masked.probes[0].find->masked &&
        masked.probes[0].find->template_hash.size() == 64);
  CHECK(!masked.probes[0].find->hsv && masked.probes[0].find->ground.empty());

  // v1.30: ranges read as HSV, and each blob's ground share.
  const SubscribeParams meadow = decode_subscribe(
      decode_request(files.at("76-subscribe.find_hsv_ground.request.json"))
          .params);
  CHECK(meadow.probes.size() == 1 && meadow.probes[0].find &&
        meadow.probes[0].find->hsv &&
        meadow.probes[0].find->ground.size() == 1 &&
        meadow.probes[0].find->ground[0].max[0] == 88 &&
        meadow.probes[0].find->ground_margin == 12);
  CHECK(!meadow.probes[0].find->ground_under && !meadow.probes[0].find->open);

  // v1.36: masks opened first, and each blob's ground right under it.
  const SubscribeParams row = decode_subscribe(
      decode_request(
          files.at("85-subscribe.find_open_ground_under.request.json"))
          .params);
  CHECK(row.probes.size() == 1 && row.probes[0].find &&
        row.probes[0].find->open && (*row.probes[0].find->open)[0] == 4.4 &&
        (*row.probes[0].find->open)[1] == 14.7 &&
        row.probes[0].find->ground_under == 0.5);

  const SubscribeParams panels = decode_subscribe(
      decode_request(files.at("87-subscribe.upright_quads.request.json"))
          .params);
  CHECK(panels.probes.size() == 1);
  if (panels.probes.size() == 1) {
    const UprightQuadsSpec& spec = panels.probes[0].upright_quads;
    CHECK(panels.probes[0].kind == kUprightQuadsKind && spec.line.size() == 3 &&
          spec.line[1] == cv::Point2d(960.5, 512) && spec.above == 270 &&
          spec.below == 81 && spec.first_level == 42 && spec.level_step == 14 &&
          spec.min_height == 39 && spec.min_fit == 0.75 && spec.scale == 0.5 &&
          spec.over.size() == 1 && spec.over[0].min[0] == 42 && spec.over_hsv);
  }

  const Request submit = decode_request(files.at("08-submit.request.json"));
  const SubmitParams batch = decode_submit(submit.params);
  CHECK(batch.batch_id == "b1");
  CHECK(batch.commands.size() == 2);
  CHECK(batch.commands[0].buttons == button_mask("Start"));
  CHECK(batch.commands[0].hold_ms == 100 &&
        batch.commands[0].cooldown_ms == 100);
  CHECK(batch.commands[1].is_wait && batch.commands[1].wait_ms == 250);
  CHECK(!batch.start_at_t_ms.has_value());

  const SubmitParams timed = decode_submit(
      decode_request(files.at("59-submit.start_at.request.json")).params);
  CHECK(timed.batch_id == "timed1" && timed.start_at_t_ms == 25000.5 &&
        timed.commands.size() == 1 &&
        timed.commands[0].buttons == button_mask("A"));

  // The Switch's Home, and its refusal by a backend without it.
  const SubmitParams home = decode_submit(
      decode_request(files.at("42-submit.home.request.json")).params);
  CHECK(home.commands.size() == 1 &&
        home.commands[0].buttons == button_mask("Home") &&
        (home.commands[0].buttons & kSwitchOnlyKeys) != 0);
  CHECK((button_mask("X") | button_mask("Y") | button_mask("ZL") |
         button_mask("ZR") | button_mask("Plus") | button_mask("Minus") |
         button_mask("LStick") | button_mask("RStick")) ==
        (kSwitchOnlyKeys & ~button_mask("Home")));
  CHECK((button_mask("L") & kSwitchOnlyKeys) == 0);
  // v1.17: the Switch's own Plus and Minus, Switch-only like Home.
  const SubmitParams skip = decode_submit(
      decode_request(files.at("51-submit.plus.request.json")).params);
  CHECK(skip.commands.size() == 2 &&
        skip.commands[0].buttons == button_mask("Plus") &&
        skip.commands[1].buttons == button_mask("Minus"));
  // v1.18: the left stick's click, the Switch keyboard's Shift.
  const SubmitParams shift = decode_submit(
      decode_request(files.at("52-submit.lstick.request.json")).params);
  CHECK(shift.commands.size() == 2 &&
        shift.commands[0].buttons == button_mask("LStick") &&
        (shift.commands[0].buttons & kSwitchOnlyKeys) != 0 &&
        shift.commands[1].buttons == button_mask("A"));
  // v1.25: the right stick's click, SV's map view toggle.
  const SubmitParams view = decode_submit(
      decode_request(files.at("65-submit.rstick.request.json")).params);
  CHECK(view.commands.size() == 1 &&
        view.commands[0].buttons == button_mask("RStick") &&
        (view.commands[0].buttons & kSwitchOnlyKeys) != 0);
  // v1.16: ZL then ZL with ZR, PLZA's ball throw.
  const SubmitParams aim = decode_submit(
      decode_request(files.at("50-submit.zl_zr.request.json")).params);
  CHECK(aim.commands.size() == 2 &&
        aim.commands[0].buttons == button_mask("ZL") &&
        aim.commands[1].buttons == (button_mask("ZL") | button_mask("ZR")) &&
        aim.commands[1].cooldown_ms == 8000);
  CHECK(error_message(pa::JsonValue(std::int64_t{42}),
                      switch_button_refusal("mgba", button_mask("Home"))) ==
        files.at("43-error.switch_button.response.json"));

  // A run: B with the left stick, chained by cooldown 0; then the right stick
  // alone. A stick left out is not set; its refusal by mGBA names it.
  const SubmitParams run = decode_submit(
      decode_request(files.at("44-submit.sticks.request.json")).params);
  CHECK(run.commands.size() == 3);
  if (run.commands.size() == 3) {
    const InputCommand& ahead = run.commands[0];
    CHECK(ahead.buttons == button_mask("B") && ahead.hold_ms == 1200 &&
          ahead.cooldown_ms == 0);
    CHECK(ahead.left_stick.has_value() && ahead.left_stick->x == 0 &&
          ahead.left_stick->y == 1 && !ahead.right_stick.has_value());
    CHECK(run.commands[1].left_stick.has_value() &&
          run.commands[1].left_stick->x == 0.5 &&
          run.commands[1].left_stick->y == 0.866);
    const InputCommand& look = run.commands[2];
    CHECK(look.buttons == 0 && !look.left_stick.has_value() &&
          look.right_stick.has_value() && look.right_stick->x == -1 &&
          look.right_stick->y == 0 && look.cooldown_ms == 100);
  }
  CHECK(error_message(pa::JsonValue(std::int64_t{44}),
                      switch_stick_refusal("mgba", "left_stick")) ==
        files.at("45-error.switch_stick.response.json"));

  const Request cancel = decode_request(files.at("12-cancel.request.json"));
  CHECK(cancel.method == "cancel");
  CHECK(!decode_cancel(cancel.params).then);
  const Request then = decode_request(files.at("48-cancel.then.request.json"));
  const CancelParams replaced = decode_cancel(then.params);
  CHECK(replaced.then && replaced.then->batch_id == "move" &&
        replaced.then->commands.size() == 2 &&
        replaced.then->commands[0].buttons ==
            (button_mask("ZL") | button_mask("X")));

  const Request status = decode_request(files.at("28-status.request.json"));
  CHECK(status.method == "status" && status.has_id);

  const Request acquire =
      decode_request(files.at("35-lease_acquire.request.json"));
  CHECK(acquire.method == "lease.acquire");
  const LeaseAcquireParams lease = decode_lease_acquire(acquire.params);
  CHECK(lease.owner == "ctl:bring-up" && lease.ttl_ms == 30000 &&
        !lease.take_over);
  const LeaseAcquireParams take = decode_lease_acquire(
      decode_request(files.at("70-lease_acquire.take_over.request.json"))
          .params);
  CHECK(take.owner == "hub-manual:difan" && take.ttl_ms == 300000 &&
        take.take_over);
  const Request release =
      decode_request(files.at("37-lease_release.request.json"));
  CHECK(release.method == "lease.release");
  const Request shutdown = decode_request(files.at("61-shutdown.request.json"));
  CHECK(shutdown.method == "shutdown" && shutdown.has_id);
}

// The lease's results and refusal reproduce the goldens; status shows the
// holder.
void check_lease(const std::map<std::string, pa::JsonValue>& files) {
  const LeaseHolder holder{2, "ctl:bring-up", "gamepilot-ctl/0.1",
                           1000,  1000,         30000};
  CHECK(lease_acquire_result(holder, 1000) ==
        result_of(files.at("36-lease_acquire.response.json")));
  CHECK(lease_release_result(true) ==
        result_of(files.at("38-lease_release.response.json")));
  CHECK(shutdown_result() == result_of(files.at("62-shutdown.response.json")));
  CHECK(error_message(pa::JsonValue(std::int64_t{16}),
                      lease_refusal(holder, 5200)) ==
        files.at("39-error.lease_held.response.json"));
  // A view-only backend's refusal.
  CHECK(error_message(pa::JsonValue(std::int64_t{3}),
                      view_only_refusal("view", "submit")) ==
        files.at("41-error.view_only.response.json"));
  pa::JsonObject no_ttl;
  no_ttl["owner"] = "pad";
  CHECK(decode_lease_acquire(no_ttl).ttl_ms == kDefaultLeaseTtlMs);
  for (const double ttl : {0.0, -5.0}) {
    pa::JsonObject bad;
    bad["owner"] = "pad";
    bad["ttl_ms"] = ttl;
    bool threw = false;
    try {
      decode_lease_acquire(bad);
    } catch (const RpcError& error) {
      threw = error.code() == kInvalidParams;
    }
    CHECK(threw);
  }
}

// keepawake.set (v1.26): the golden decodes to its setting and the result
// reproduces the golden; a key that is no keep-awake key, or seconds out of
// range, are refused as bad params.
void check_keepawake_set(const std::map<std::string, pa::JsonValue>& files) {
  const Request set = decode_request(files.at("66-keepawake_set.request.json"));
  CHECK(set.method == "keepawake.set" && set.has_id);
  const KeepAwakeSetParams params = decode_keepawake_set(set.params);
  CHECK(params.seconds == 180 && params.key == "RStickNudge");
  CHECK(keepawake_set_result(params.seconds, params.key) ==
        result_of(files.at("67-keepawake_set.response.json")));
  for (const char* bad :
       {R"({"seconds":180,"key":"Q"})", R"({"seconds":-1,"key":"B"})",
        R"({"seconds":86401,"key":"B"})", R"({"seconds":180})"}) {
    bool threw = false;
    try {
      decode_keepawake_set(parse_message(bad).to_object_throw());
    } catch (const RpcError& error) {
      threw = error.code() == kInvalidParams;
    }
    CHECK(threw);
  }
}

// A core.upright_quads@1 subscribe with these fields in place of its own.
std::string quads_subscribe(
    const std::map<std::string, std::string>& changed = {}) {
  std::map<std::string, std::string> fields{
      {"box", R"({"x":0.0,"y":0.0,"w":0.5,"h":1.0})"},
      {"line", "[[0,200]]"},
      {"above", "150"},
      {"below", "40"},
      {"first_level", "60"},
      {"level_step", "20"},
      {"min_height", "30"},
      {"min_fit", "0.75"},
      {"scale", "1"}};
  for (const auto& [name, value] : changed) {
    fields[name] = value;
  }
  std::string text =
      R"({"probes":[{"id":"p","kind":"core.upright_quads@1","delivery":"latest")";
  for (const auto& [name, value] : fields) {
    text += ",\"" + name + "\":" + value;
  }
  return text + "}]}";
}

// core.upright_quads@1 (v1.37) refuses a line that runs back or has no point,
// and each limit out of range.
void check_upright_quads_refusals() {
  const auto refused = [](const std::string& name, const std::string& value) {
    try {
      decode_subscribe(
          parse_message(quads_subscribe({{name, value}})).to_object_throw());
    } catch (const RpcError& error) {
      return error.code() == kInvalidParams;
    }
    return false;
  };
  const std::string range = R"({"min":[0,0,0],"max":[9,9,9]})";
  const std::vector<std::pair<std::string, std::string>> taken = {
      {"line", "[[0,5],[9,7]]"},  {"above", "0"},         {"below", "0"},
      {"first_level", "1"},       {"first_level", "255"}, {"level_step", "1"},
      {"level_step", "255"},      {"min_height", "0.1"},  {"min_fit", "0"},
      {"min_fit", "1"},           {"scale", "0.1"},       {"space", R"("rgb")"},
      {"over", "[" + range + "]"}};
  for (const auto& [name, value] : taken) {
    CHECK(!refused(name, value));
  }
  const std::vector<std::pair<std::string, std::string>> bad = {
      {"line", "[]"},
      {"line", "[[9,5],[9,7]]"},
      {"line", "[[0]]"},
      {"line", "[5]"},
      {"above", "-1"},
      {"below", "-1"},
      {"first_level", "0"},
      {"first_level", "256"},
      {"level_step", "0"},
      {"level_step", "256"},
      {"min_height", "0"},
      {"min_fit", "-0.1"},
      {"min_fit", "1.5"},
      {"scale", "0"},
      {"scale", "1.1"},
      {"over", "[]"},
      {"space", R"("lab")"},
      {"feet", "1"},
      {"over", R"([{"min":[9,0,0],"max":[1,0,0]}])"}};
  for (const auto& [name, value] : bad) {
    CHECK(refused(name, value));
  }
}

// core.pixel_shifts@1 (v1.39) refuses a part of the picture, no focal length, a
// plane without a unit normal, and each setting out of range.
void check_pixel_shifts_refusals() {
  const auto refused = [](const std::string& box, const std::string& fields) {
    try {
      decode_subscribe(
          parse_message(R"({"probes":[{"id":"p","kind":"core.pixel_shifts@1",)"
                        R"("delivery":"latest","box":)" +
                        box + fields + "}]}")
              .to_object_throw());
    } catch (const RpcError& error) {
      return error.code() == kInvalidParams;
    }
    return false;
  };
  const std::string whole = R"({"x":0,"y":0,"w":1,"h":1})";
  const std::string focal = R"(,"focal":0.7)";
  const auto planes = [&focal](int count, const std::string& plane) {
    std::string list = plane;
    for (int i = 1; i < count; ++i) {
      list += "," + plane;
    }
    return focal + R"(,"planes":[)" + list + "]";
  };
  const std::string level = R"({"up":[0,-1,0],"move_per_s":[0,0,2]})";
  for (const std::string& fields :
       {focal, focal + R"(,"work_width":64)", focal + R"(,"work_width":640)",
        focal + R"(,"step":2)", focal + R"(,"step":32)", planes(8, level),
        focal + R"(,"planes":[])"}) {
    CHECK(!refused(whole, fields));
  }
  for (const std::string& fields :
       {std::string(), std::string(R"(,"focal":0)"),
        focal + R"(,"work_width":63)", focal + R"(,"work_width":641)",
        focal + R"(,"work_width":320.5)", focal + R"(,"step":1)",
        focal + R"(,"step":33)", focal + R"(,"step":4.5)",
        focal + R"(,"min_dt_ms":-1)", focal + R"(,"exclude":[])",
        planes(9, level), planes(1, "5"), planes(1, R"({"up":[0,-1,0]})"),
        planes(1, R"({"up":[0,-1.1,0],"move_per_s":[0,0,2]})"),
        planes(1, R"({"up":[0,-1],"move_per_s":[0,0,2]})"),
        planes(1, R"({"up":[0,-1,0],"move_per_s":[0,0,"2"]})")}) {
    CHECK(refused(whole, fields));
  }
  for (const char* box :
       {R"({"x":0.1,"y":0,"w":0.9,"h":1})", R"({"x":0,"y":0.1,"w":1,"h":0.9})",
        R"({"x":0,"y":0,"w":0.9,"h":1})", R"({"x":0,"y":0,"w":1,"h":0.9})"}) {
    CHECK(refused(box, focal));
  }
}

// The probe on a frame twice as large as the 640x360 game picture in its
// middle: the box is of the picture and the quads are in its game pixels.
void check_upright_quads_on_a_frame() {
  const cv::Size game(640, 360);
  const cv::Rect picture(cv::Point(320, 180), game * 2);
  cv::Mat frame(game.height * 3, game.width * 3, CV_8UC3, cv::Scalar(0, 0, 0));
  frame(picture).setTo(cv::Scalar(40, 160, 40));
  // One wall in the left half of the picture, one in the right.
  for (const int left : {200, 400}) {
    const cv::Rect wall(left, 100, 80, 100);
    frame(cv::Rect(picture.tl() + wall.tl() * 2, wall.size() * 2))
        .setTo(cv::Scalar(200, 190, 180));
  }
  Viewport viewport;
  viewport.picture = Box{1.0 / 6, 1.0 / 6, 2.0 / 3, 2.0 / 3};
  viewport.game_width = game.width;
  viewport.game_height = game.height;

  const auto quads_in = [&](const std::string& box) {
    const SubscribeParams asked = decode_subscribe(
        parse_message(quads_subscribe({{"box", box}})).to_object_throw());
    FrameProbe probe = map_probe(asked.probes.at(0), TemplateStore{}, viewport,
                                 frame.cols, frame.rows);
    return std::get<UprightQuads>(evaluate_probe(probe, frame).value()).quads;
  };
  const std::array<std::pair<const char*, double>, 2> halves = {
      {{R"({"x":0.0,"y":0.0,"w":0.5,"h":1.0})", 200},
       {R"({"x":0.5,"y":0.0,"w":0.5,"h":1.0})", 400}}};
  for (const auto& [box, left] : halves) {
    const std::vector<UprightQuad> quads = quads_in(box);
    CHECK(quads.size() == 1);
    if (quads.size() == 1) {
      CHECK(std::abs(quads[0].left - left) <= 1 &&
            std::abs(quads[0].right - left - 80) <= 1 &&
            std::abs(quads[0].top[0] - 100) <= 1 &&
            std::abs(quads[0].bottom[1] - 200) <= 1);
    }
  }
}

// core.camera_place@1 (v1.34) refuses no maps, no focal length and settings out
// of range.
void check_camera_place_refusals() {
  const std::string head =
      R"({"probes":[{"id":"p","kind":"core.camera_place@1",)"
      R"("box":{"x":0.0,"y":0.0,"w":1.0,"h":1.0},"delivery":"latest",)";
  const std::string whole = head + R"("focal":0.6,"maps":["a"])";
  const auto refused = [](const std::string& text) {
    try {
      decode_subscribe(parse_message(text).to_object_throw());
    } catch (const RpcError& error) {
      return error.code() == kInvalidParams;
    }
    return false;
  };
  CHECK(!refused(whole + "}]}"));
  CHECK(refused(head + R"("focal":0.6,"maps":[]}]})"));
  CHECK(refused(head + R"("maps":["a"]}]})"));
  for (const char* bad :
       {R"("guide_px":[])", R"("guide_px":[4.0,-1.0])", R"("guide_px":["4"])",
        R"("ratio":1.0)", R"("inlier_px":0.0)", R"("min_inliers":25)"}) {
    CHECK(refused(whole + "," + bad + "}]}"));
  }
}

// core.ocr@1 (v1.38): its request, and the settings it refuses.
void check_ocr_subscribe(const std::map<std::string, pa::JsonValue>& files) {
  const SubscribeParams asked = decode_subscribe(
      decode_request(files.at("89-subscribe.ocr.request.json")).params);
  CHECK(asked.probes.size() == 1);
  if (asked.probes.size() == 1) {
    CHECK(asked.probes[0].kind == kOcrKind && asked.probes[0].ocr.invert &&
          asked.probes[0].ocr.min_dt_ms == 250.0);
  }
  const auto refused = [](const std::string& setting) {
    try {
      decode_subscribe(
          parse_message(
              R"({"probes":[{"id":"p","kind":"core.ocr@1",)"
              R"("box":{"x":0.0,"y":0.0,"w":1.0,"h":1.0},"delivery":"latest",)" +
              setting + "}]}")
              .to_object_throw());
    } catch (const RpcError& error) {
      return error.code() == kInvalidParams;
    }
    return false;
  };
  CHECK(!refused(R"("invert":false)"));
  CHECK(refused(R"("invert":1)"));
  CHECK(refused(R"("min_dt_ms":-1.0)"));
  CHECK(refused(R"("words":[])"));
}

// core.keyframe_match@1 (v1.31) refuses no references, a non-hash
// reference, a ratio of 1, a fractional work width and an unknown key.
void check_keyframe_refusals() {
  const std::string head =
      R"({"probes":[{"id":"k","kind":"core.keyframe_match@1",)"
      R"("box":{"x":0.0,"y":0.0,"w":1.0,"h":1.0},"delivery":"latest",)";
  for (const char* bad : {R"("references":[]}]})", R"("references":[3]}]})",
                          R"("references":["a"],"ratio":1.0}]})",
                          R"("references":["a"],"work_width":640.5}]})",
                          R"("references":["a"],"inliers":40}]})"}) {
    bool threw = false;
    try {
      decode_subscribe(parse_message(head + bad).to_object_throw());
    } catch (const RpcError& error) {
      threw = error.code() == kInvalidParams;
    }
    CHECK(threw);
  }
}

// The golden upload decodes to a 3x2 PNG whose hash is the golden response's.
void check_upload(const std::map<std::string, pa::JsonValue>& files) {
  const Request upload =
      decode_request(files.at("15-upload_template.request.json"));
  CHECK(upload.method == "probe.upload_template");
  TemplateStore store;
  const auto hash = store.add_png(decode_upload_template(upload.params).png);
  CHECK(hash.has_value());
  if (!hash) {
    return;
  }
  CHECK(result_message(pa::JsonValue(std::int64_t{7}),
                       upload_template_result(*hash)) ==
        files.at("16-upload_template.response.json"));
  const cv::Mat* image = store.find(*hash);
  CHECK(image != nullptr && image->cols == 3 && image->rows == 2);
  if (image != nullptr) {
    // Top-right pixel is pure red: BGR (0, 0, 255).
    CHECK(image->at<cv::Vec3b>(0, 2) == cv::Vec3b(0, 0, 255));
  }
  CHECK(store.add_png(decode_upload_template(upload.params).png) == hash);
}

// The golden map holds two points and their descriptors; its hash is the golden
// response's. A cut map, one with no point and one with a NaN are refused.
void check_point_map_upload(const std::map<std::string, pa::JsonValue>& files) {
  const Request upload =
      decode_request(files.at("80-upload_point_map.request.json"));
  CHECK(upload.method == "probe.upload_point_map");
  const UploadPointMapParams params = decode_upload_point_map(upload.params);
  PointMapStore store;
  const auto hash = store.add(params.points, params.descriptors);
  CHECK(hash.has_value());
  if (!hash) {
    return;
  }
  CHECK(result_message(pa::JsonValue(std::int64_t{80}),
                       upload_point_map_result(*hash)) ==
        files.at("81-upload_point_map.response.json"));
  const PointMap* map = store.find(*hash);
  CHECK(map != nullptr && map->points.rows == 2 && map->descriptors.rows == 2);
  if (map != nullptr) {
    CHECK(map->points.at<double>(0, 2) == 3.5 &&
          map->points.at<double>(1, 0) == -1.5);
    CHECK(map->descriptors.at<float>(0, 127) == 127 &&
          map->descriptors.at<float>(1, 127) == 255);
  }
  CHECK(store.add(params.points, params.descriptors) == hash);
  CHECK(store.find("gone") == nullptr);

  CHECK(!store.add("", ""));
  CHECK(!store.add(params.points, params.descriptors.substr(1)));
  CHECK(!store.add(params.points.substr(1), params.descriptors));
  std::string not_a_number = params.points;
  not_a_number.replace(0, 4, std::string("\x00\x00\xc0\x7f", 4));
  CHECK(!store.add(not_a_number, params.descriptors));
}

void check_encoders(const std::map<std::string, pa::JsonValue>& files) {
  const BackendInfo mgba{.kind = "mgba",
                         .game_code = "BPRE",
                         .frame_rate = 59.7275,
                         .width = 240,
                         .height = 160,
                         .viewport = Viewport{Box{0, 0, 1, 1}, 240, 160},
                         .timing = Timing::kLockstep,
                         .takes_input = true};
  CHECK(hello_result(mgba) == result_of(files.at("02-hello.response.json")));
  CHECK(load_state_result(1200, 1) ==
        result_of(files.at("04-load_state.response.json")));
  CHECK(load_state_result(0, 2) ==
        result_of(files.at("54-reset.response.json")));
  CHECK(save_result(5400) ==
        result_of(files.at("25-save_state.response.json")));
  CHECK(save_result(5460) ==
        result_of(files.at("27-save_frame.response.json")));
  CHECK(subscribe_result({"menu_panel"}) ==
        result_of(files.at("06-subscribe.response.json")));
  CHECK(submit_result("b1", 1203) ==
        result_of(files.at("09-submit.response.json")));
  CHECK(cancel_result(1240) == result_of(files.at("13-cancel.response.json")));

  DaemonStatus status;
  status.t_ms = 60012.5;
  status.backend = "switch";
  status.client = "gamepilot-programs/0.1";
  status.clients = 2;
  status.lease = LeaseHolder{1,   "gamepilot-programs/0.1",
                             "gamepilot-programs/0.1", 212.5, 212.5, 60000};
  status.fidelity = "latest";
  status.health.threads = {ThreadBeat{"capture", 3601, 60010.2},
                           ThreadBeat{"server", 3599, 60011.9}};
  status.health.ring_depth = 2;
  status.health.ring_capacity = 8;
  status.health.gaps = 1;
  status.health.gap_frames = 3;
  CHECK(status_result(status) ==
        result_of(files.at("29-status.response.json")));
  status.client.reset();
  CHECK(status_result(status).get_value("client")->is_null());
  status.lease.reset();
  CHECK(status_result(status).get_value("lease")->is_null());

  CHECK(result_message(pa::JsonValue(std::int64_t{4}),
                       submit_result("b1", 1203)) ==
        files.at("09-submit.response.json"));

  CHECK(stop_notification("stopped by user") ==
        files.at("32-stop.notification.json"));
  // The program's watch notes are notifications the daemon passes to the page.
  for (const char* name :
       {"30-watch_plan.notification.json", "31-watch_log.notification.json",
        "33-watch_run.notification.json",
        "60-watch_counters.notification.json",
        "84-watch_boxes.notification.json"}) {
    const Request note = decode_request(files.at(name));
    CHECK(!note.has_id && note.method.starts_with("watch."));
  }

  const ColorStats stats{{248.1, 248.0, 247.9}, {6.2, 6.1, 6.3}};
  const pa::JsonValue frame = frame_notification(
      1201, 1, 20113.6, probe_results_json({{"menu_panel", stats}}));
  CHECK(frame == files.at("07-frame.notification.json"));
  const ProbeResult cursor = TemplateMatch{0.000412, 0.75, 0.0625};
  const ProbeResult word = TemplateMatch{0.021875, 0.39167, 0.06875};
  CHECK(frame_notification(1260, 1, 21101.4,
                           probe_results_json({{"cursor", cursor},
                                               {"bag.1/TM CASE", word}})) ==
        files.at("18-frame.template_match.notification.json"));
  const ProbeResult eye = TemplateNcc{0.874215, 0.4625, 0.41296};
  CHECK(frame_notification(1001, 0, 16683.3,
                           probe_results_json({{"eye.player", eye}})) ==
        files.at("57-frame.template_ncc.notification.json"));
  const ProbeResult capture =
      GrayPixels{4, 3,
                 std::string("\x0c\x28\xc8\xd2\x0f\x2c\xbe\xcd\x12\x3c"
                             "\x78\x82")};
  CHECK(frame_notification(1201, 0, 20033.4,
                           probe_results_json({{"eye.capture", capture}})) ==
        files.at("64-frame.gray_pixels.notification.json"));
  const ProbeResult ground_flow =
      MotionFlowResult{-0.012, 0.004, 0.013, 0.003, 0.78, 0.91, 33.3,
                       std::nullopt};
  const ProbeResult sky_flow = MotionFlowResult{
      -0.01,
      0.0,
      0.01,
      0.0,
      0.85,
      1.0,
      66.667,
      std::vector<MotionFlowCell>{{-0.01, 0.0, 0.84}, {-0.01, 0.0, 0.86}}};
  CHECK(frame_notification(1300, 0, 21666.7,
                           probe_results_json({{"ground_flow", ground_flow},
                                               {"sky_flow", sky_flow}})) ==
        files.at("69-frame.motion_flow.notification.json"));
  const ProbeResult rock_spot =
      KeyframeMatch{{KeyframeHit{49, -0.22133, 0.0127, 1.0798, -0.23},
                     KeyframeHit{55, 0.09905, -0.0213, 1.0952, 1.14}}};
  CHECK(frame_notification(2590, 0, 43300.0,
                           probe_results_json({{"rock_spot", rock_spot}})) ==
        files.at("78-frame.keyframe_match.notification.json"));
  const CameraPlaceHit seen{.x = -0.0999,
                            .y = -0.0195,
                            .z = 1.5338,
                            .yaw = -31.041,
                            .tilt = 2.107,
                            .inliers = 498,
                            .matched = 468,
                            .rival = 94,
                            .roll = -0.279,
                            .sd = {0.0003, 0.00041, 0.00043, 0.00311, 0.00368}};
  const ProbeResult place = CameraPlace{1805, 30083.3, {seen, std::nullopt}};
  CHECK(frame_notification(1812, 0, 30200.0,
                           probe_results_json({{"place", place}})) ==
        files.at("83-frame.camera_place.notification.json"));
  const ProbeResult name = OcrText{2401, 40016.7, "火焰魔法 Lv.3", 0.98765};
  CHECK(frame_notification(2408, 0, 40133.3,
                           probe_results_json({{"skill", name}})) ==
        files.at("90-frame.ocr.notification.json"));
  const ProbeResult panels = UprightQuads{{UprightQuad{.left = 870,
                                                       .right = 918,
                                                       .top = {438.5, 436.25},
                                                       .bottom = {540, 538.75},
                                                       .level = 168,
                                                       .fit = 0.95,
                                                       .over = 0.125},
                                           UprightQuad{.left = 918,
                                                       .right = 1038,
                                                       .top = {436, 441},
                                                       .bottom = {538, 540.5},
                                                       .level = 126,
                                                       .fit = 0.875,
                                                       .over = 0.0}}};
  CHECK(frame_notification(5122, 0, 85420.6,
                           probe_results_json({{"huts.panels", panels}})) ==
        files.at("88-frame.upright_quads.notification.json"));
  // The largest shifts and misses are held at the ends of their range.
  const ProbeResult moved = PixelShiftsReading{
      1805, 30083.3, 216.7,
      PixelShifts{
          3,
          2,
          {PixelShift{1, 0, 0}, PixelShift{-2.5F, 16, 0.0625F},
           PixelShift{0, -16, 1.5F}, PixelShift{0.0625F, 0.5F, 15.9375F},
           PixelShift{-0.0625F, -3000, kNoWayBack},
           PixelShift{3000, 8, 0.5F}}}};
  CHECK(frame_notification(1812, 0, 30200.0,
                           probe_results_json({{"ground", moved}})) ==
        files.at("92-frame.pixel_shifts.notification.json"));
  CHECK(gap_notification(1002, 1004, 16683.3, 16750.0) ==
        files.at("58-gap.notification.json"));
  CHECK(result_message(pa::JsonValue(std::int64_t{10}),
                       unsubscribe_result({"bag.1/TM CASE"})) ==
        files.at("22-unsubscribe.response.json"));
  const ProbeResult no_arrow = ColorCount{0.0, std::nullopt};
  const ProbeResult arrow =
      ColorCount{0.013333, std::array<double, 3>{224.0, 48.5, 40.25}};
  CHECK(frame_notification(1302, 1, 21804.7,
                           probe_results_json({{"arrow_line1", no_arrow},
                                               {"arrow_line2", arrow}})) ==
        files.at("20-frame.color_count.notification.json"));
  FindResult chevron;
  Blob blob;
  blob.filter = 1;
  blob.box = cv::Rect(1418, 982, 32, 20);
  blob.area = 230;  // 0.359375 of 32 x 20
  blob.stray = 0.0;
  blob.overlap = 0.585443;
  chevron.blobs.push_back(blob);
  const ProbeResult glyph = LineShares{
      {3.0 / 8, 4.0 / 8, 2.0 / 8, 2.0 / 8, 4.0 / 8, 3.0 / 8, 2.0 / 8},
      {1.0 / 7, 3.0 / 7, 4.0 / 7, 3.0 / 7, 2.0 / 7, 3.0 / 7, 3.0 / 7,
       1.0 / 7}};
  CHECK(frame_notification(
            5120, 0, 85337.2,
            probe_results_json({{"controls_hint.glyph", glyph},
                                {"advance_arrow", chevron},
                                {"choice_arrow", FindResult{}}})) ==
        files.at("47-frame.line_shares_find.notification.json"));
  CHECK(batch_done_notification("b1", 1230, 20599.0) ==
        files.at("10-batch_done.notification.json"));

  pa::JsonObject data;
  data["kind"] = "core.barcode@1";
  const RpcError unknown(kUnknownProbeKind, "unknown probe kind",
                         std::move(data));
  CHECK(error_message(pa::JsonValue(std::int64_t{5}), unknown) ==
        files.at("11-error.unknown_kind.response.json"));

  CHECK(wire_log_line("out", 20113.7, frame.clone()) ==
        files.at("14-wire_log.line.json"));
  // The wire log line round-trips through the daemon's one-line encoding.
  CHECK(parse_message(to_line(files.at("14-wire_log.line.json"))) ==
        files.at("14-wire_log.line.json"));
  // The keep-awake press, the daemon's own line.
  CHECK(wire_log_line("daemon", 180412.5,
                      keepawake_notification("B", 180000)) ==
        files.at("34-keepawake.line.json"));
  // An input line names its connection and the lease owner.
  const pa::JsonValue& input_line =
      files.at("40-wire_log.input_owner.line.json");
  CHECK(wire_log_line("in", 30512.4,
                      input_line.to_object()->get_value_throw("msg").clone(),
                      2, std::string("ctl:bring-up")) == input_line);
}

// The first frame sends every result; a later one only the results that
// changed; a forgotten probe is sent again.
void check_changed_results(const std::map<std::string, pa::JsonValue>& files) {
  const ProbeResult word = TemplateMatch{0.021875, 0.39167, 0.06875};
  const ProbeResult cursor_up = TemplateMatch{0.000412, 0.75, 0.0625};
  const ProbeResult cursor_down = TemplateMatch{0.000412, 0.75, 0.125};
  SentResults sent;
  CHECK(frame_notification(1260, 1, 21101.4,
                           sent.take_changed({{"cursor", cursor_up},
                                              {"bag.1/TM CASE", word}})) ==
        files.at("18-frame.template_match.notification.json"));
  CHECK(frame_notification(1261, 1, 21118.1,
                           sent.take_changed({{"cursor", cursor_down},
                                              {"bag.1/TM CASE", word}})) ==
        files.at("23-frame.changed_only.notification.json"));
  CHECK(sent.take_changed({{"cursor", cursor_down}, {"bag.1/TM CASE", word}})
            .empty());
  sent.forget("bag.1/TM CASE");
  CHECK(sent.take_changed({{"cursor", cursor_down}, {"bag.1/TM CASE", word}})
            .size() == 1);
  sent.forget_all();
  CHECK(sent.take_changed({{"cursor", cursor_down}, {"bag.1/TM CASE", word}})
            .size() == 2);

  // core.motion_flow@1 deduplicates without dt_ms so frozen frames do not
  // spam under live clock jitter; a changed flow field still emits with its
  // current dt_ms.
  const ProbeResult frozen_a =
      MotionFlowResult{0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 16.667, std::nullopt};
  const ProbeResult frozen_b =
      MotionFlowResult{0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 16.712, std::nullopt};
  const ProbeResult moving =
      MotionFlowResult{-0.01, 0.0, 0.01, 0.0, 0.9, 1.0, 33.333, std::nullopt};
  SentResults flow_sent;
  const pa::JsonObject first_flow =
      flow_sent.take_changed({{"ground", frozen_a}});
  CHECK(first_flow.size() == 1);
  CHECK(flow_sent.take_changed({{"ground", frozen_b}}).empty());
  const pa::JsonObject moved_flow = flow_sent.take_changed({{"ground", moving}});
  CHECK(moved_flow.size() == 1);
  if (const pa::JsonObject* entry = moved_flow.get_object("ground")) {
    CHECK(entry->get_double_default("dt_ms", 0.0) == 33.333);
  }
}

void check_errors() {
  bool threw = false;
  try {
    parse_message("{not json");
  } catch (const RpcError& error) {
    threw = error.code() == kParseError;
  }
  CHECK(threw);

  threw = false;
  try {
    decode_request(
        parse_message(R"({"jsonrpc":"1.0","id":1,"method":"hello"})"));
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidRequest;
  }
  CHECK(threw);

  threw = false;
  try {
    decode_submit(
        parse_message(
            R"({"batch_id":"x","commands":[{"press":["Z"],"hold_ms":10}]})")
            .to_object_throw());
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidParams;
  }
  CHECK(threw);

  threw = false;
  try {
    decode_subscribe(
        parse_message(
            R"({"probes":[{"id":"p","kind":"core.template_match@1","delivery":"every","box":{"x":0,"y":0,"w":1,"h":1}}]})")
            .to_object_throw());
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidParams;
  }
  CHECK(threw);  // a template match needs its template

  const auto subscribe_error = [](const char* probe) {
    try {
      decode_subscribe(
          parse_message(std::string(R"({"probes":[)") + probe + "]}")
              .to_object_throw());
    } catch (const RpcError& error) {
      return error.code() == kInvalidParams;
    }
    return false;
  };
  const char* const kBox =
      R"("box":{"x":0,"y":0,"w":1,"h":1},"delivery":"every")";
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.color_count@1",)") + kBox +
       R"(,"min":[0,0,0]})")
          .c_str()));  // a color count needs both ends
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.color_count@1",)") + kBox +
       R"(,"min":[0,0,0],"max":[0,256,0]})")
          .c_str()));  // channels are 0..255
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.color_count@1",)") + kBox +
       R"(,"min":[9,0,0],"max":[8,0,0]})")
          .c_str()));  // min above max
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.color_stats@1",)") + kBox +
       R"(,"min":[0,0,0],"max":[1,1,1]})")
          .c_str()));  // a range only for color counts
  const std::string shares =
      std::string(R"({"id":"p","kind":"core.line_shares@1",)") + kBox;
  CHECK(subscribe_error((shares + "}").c_str()));  // a test is required
  CHECK(subscribe_error((shares + R"(,"test":[]})").c_str()));  // not empty
  CHECK(subscribe_error(
      (shares + R"(,"test":[{"weights":[1,0],"op":">","value":1}]})")
          .c_str()));  // three weights
  CHECK(subscribe_error(
      (shares + R"(,"test":[{"weights":[1,0,0],"op":"=","value":1}]})")
          .c_str()));  // > >= < <= only
  CHECK(subscribe_error(
      (shares + R"(,"test":[{"weights":[1,0,0],"op":">","value":1.5}]})")
          .c_str()));  // integers
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.color_stats@1",)") + kBox +
       R"(,"test":[{"weights":[1,0,0],"op":">","value":1}]})")
          .c_str()));  // a test only for line shares
  const std::string find =
      std::string(R"({"id":"p","kind":"core.find@1",)") + kBox;
  const std::string filter = R"(,"filters":[{"min":[0,0,0],"max":[9,9,9]}])";
  CHECK(subscribe_error((find + filter + "}").c_str()));  // min_area needed
  CHECK(subscribe_error(
      (find + R"(,"filters":[],"min_area":1})").c_str()));  // a filter
  CHECK(subscribe_error((find + filter + R"(,"min_area":0})").c_str()));
  CHECK(subscribe_error(
      (find + filter + R"(,"min_area":5,"max_area":4})").c_str()));
  CHECK(subscribe_error(
      (find + filter + R"(,"min_area":1,"min_size":[1]})").c_str()));
  CHECK(subscribe_error(
      (find + filter + R"(,"min_area":1,"margin":-1})").c_str()));
  CHECK(subscribe_error(
      (find + filter + R"(,"min_area":1,"ink":{"min":[0,0,0],"max":[1,1,1]}})")
          .c_str()));  // ink only for template_match
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.template_match@1",)") + kBox +
       R"(,"template":"t","ink":{"min":[9,0,0],"max":[8,0,0]}})")
          .c_str()));  // ink min above max
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.color_stats@1",)") + kBox +
       R"(,"ink":{"min":[0,0,0],"max":[1,1,1]}})")
          .c_str()));  // ink only for template matches
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.template_match@1",)") + kBox +
       R"(,"template":"t","skip_seams":true})")
          .c_str()));  // skip_seams needs ink
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.template_match@1",)") + kBox +
       R"(,"template":"t","ink":{"min":[0,0,0],"max":[1,1,1]},"skip_seams":1})")
          .c_str()));  // skip_seams is a boolean
  CHECK(subscribe_error((find + filter + R"(,"min_area":1,"skip_seams":true})")
                            .c_str()));  // skip_seams only for template_match
  const std::string ncc_probe =
      std::string(R"({"id":"p","kind":"core.template_ncc@1",)") + kBox;
  CHECK(subscribe_error((ncc_probe + "}").c_str()));  // needs template
  CHECK(subscribe_error(
      (ncc_probe +
       R"(,"template":"t","ink":{"min":[0,0,0],"max":[1,1,1]}})")
          .c_str()));  // no ink on template_ncc
  CHECK(subscribe_error(
      (ncc_probe + R"(,"template":"t","skip_seams":true})")
          .c_str()));  // no skip_seams on template_ncc
  CHECK(subscribe_error((ncc_probe + R"(,"template":"t","scale":0})")
                            .c_str()));  // scale must be positive
  CHECK(subscribe_error((ncc_probe + R"(,"template":"t","scale":"big"})")
                            .c_str()));  // scale is a number
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.template_match@1",)") + kBox +
       R"(,"template":"t","scale":0.85})")
          .c_str()));  // scale only for template_ncc
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.gray_pixels@1",)") + kBox +
       R"(,"scale":0})")
          .c_str()));  // gray_pixels scale must be positive
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.gray_pixels@1",)") + kBox +
       R"(,"scale":1.5})")
          .c_str()));  // gray_pixels scale at most 1
  CHECK(subscribe_error(
      (std::string(R"({"id":"p","kind":"core.gray_pixels@1",)") + kBox +
       R"(,"template":"t"})")
          .c_str()));  // unexpected field on gray_pixels
  CHECK(subscribe_error(
      (find + filter + R"(,"min_area":1,"unknown":true})")
          .c_str()));  // unexpected field on find

  threw = false;
  try {
    decode_submit(
        parse_message(
            R"({"batch_id":"x","start_at_t_ms":-1,"commands":[]})")
            .to_object_throw());
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidParams;
  }
  CHECK(threw);  // start_at_t_ms must be >= 0

  // A stick is [x, y], each a number in -1..1.
  const auto stick_error = [](const char* stick) {
    try {
      decode_submit(
          parse_message(
              std::string(
                  R"({"batch_id":"b","commands":[{"press":[],"left_stick":)") +
              stick + R"(,"hold_ms":1}]})")
              .to_object_throw());
    } catch (const RpcError& error) {
      return error.code() == kInvalidParams;
    }
    return false;
  };
  CHECK(stick_error("[1.5,0]"));
  CHECK(stick_error("[0,-1.01]"));
  CHECK(stick_error("[0]"));
  CHECK(stick_error("[0,0,0]"));
  CHECK(stick_error(R"(["up",0])"));
  CHECK(!stick_error("[-1,1]"));

  threw = false;
  try {
    decode_unsubscribe(parse_message(R"({"ids":[1]})").to_object_throw());
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidParams;
  }
  CHECK(threw);

  threw = false;
  try {
    decode_upload_template(
        parse_message(R"({"png":"not base64"})").to_object_throw());
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidParams;
  }
  CHECK(threw);
}

// Run records (v1.29): hello's run decodes; an unknown record is refused;
// viewport.set decodes and its result reproduces the golden for the native
// viewport; the run-attached refusal reproduces its golden error.
void check_run_records(const std::map<std::string, pa::JsonValue>& files) {
  const Request hello = decode_request(files.at("71-hello.run.request.json"));
  const HelloParams params = decode_hello(hello.params);
  CHECK(params.run.has_value() && params.run->checkpoint == "02.31" &&
        params.run->record == "frames" &&
        params.run->folder == "/runs/2026-12-07-console-a-02.31-1");
  CHECK(!decode_hello(decode_request(files.at("01-hello.request.json")).params)
             .run.has_value());
  bool threw = false;
  try {
    decode_hello(parse_message(R"({"protocol":1,"client":"c","run":)"
                               R"({"folder":"/r","checkpoint":"1",)"
                               R"("record":"all"}})")
                     .to_object_throw());
  } catch (const RpcError& error) {
    threw = error.code() == kInvalidParams;
  }
  CHECK(threw);
  const Request set = decode_request(files.at("72-viewport_set.request.json"));
  CHECK(set.method == "viewport.set" &&
        decode_viewport_set(set.params).viewport == "native");
  CHECK(viewport_set_result(native_switch_viewport()) ==
        result_of(files.at("73-viewport_set.response.json")));
  CHECK(error_message(pa::JsonValue(std::int64_t{71}),
                      run_attached_refusal(3)) ==
        files.at("74-error.run_attached.response.json"));
}

}  // namespace

int main() {
  const auto files = load_contracts();
  // One per protocol/v1 golden file. The checks below index files by name,
  // so they run only when every one is there.
  constexpr std::size_t kGoldenFiles = 92;
  CHECK(files.size() == kGoldenFiles);
  if (files.size() == kGoldenFiles) {
    check_requests(files);
    check_lease(files);
    check_keepawake_set(files);
    check_run_records(files);
    check_upload(files);
    check_point_map_upload(files);
    check_encoders(files);
    check_ocr_subscribe(files);
    check_changed_results(files);
  }
  check_errors();
  check_keyframe_refusals();
  check_camera_place_refusals();
  check_upright_quads_refusals();
  check_upright_quads_on_a_frame();
  check_pixel_shifts_refusals();
  return TEST_RESULT();
}
