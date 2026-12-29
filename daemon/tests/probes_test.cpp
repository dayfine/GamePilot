// The probe kinds on synthetic frames, the viewport mapping (the GBA picture
// in the Switch frame, and a full-screen native Switch game), base64 decoding,
// and the input schedule's frame rounding.

#include "probes.h"

#include <cmath>
#include <cstdint>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <optional>
#include <string>
#include <vector>

#include "base64.h"
#include "check.h"
#include "probe_evaluation.h"
#include "schedule.h"
#include "template_store.h"

using namespace gamepilot;

namespace {

bool near(double a, double b) { return std::abs(a - b) < 1e-6; }

// The pixel rectangle of a frame-normalized box in a 240x160 frame.
cv::Rect gba_pixels(const Box& box) { return box_to_pixels(box, 240, 160); }

void check_color_stats() {
  // A 240x160 BGR frame: black, with a pure red block in the right half of the
  // top rows.
  cv::Mat frame(160, 240, CV_8UC3, cv::Scalar(0, 0, 0));
  frame(cv::Rect(120, 0, 120, 16)).setTo(cv::Scalar(0, 0, 255));

  const ColorStats inside =
      color_stats(frame, gba_pixels(Box{0.5, 0.0, 0.5, 0.1}));
  CHECK(near(inside.mean[0], 255) && near(inside.mean[1], 0) &&
        near(inside.mean[2], 0));
  CHECK(near(inside.stddev[0], 0));

  // Left half of the box red, right half black: mean 127.5, stddev 127.5 in
  // red.
  const ColorStats half =
      color_stats(frame, gba_pixels(Box{0.25, 0.0, 0.5, 0.1}));
  CHECK(near(half.mean[0], 127.5) && near(half.stddev[0], 127.5));
  CHECK(near(half.mean[2], 0));

  CHECK(gba_pixels(Box{0.7, 0.02, 0.28, 0.5}) == cv::Rect(168, 3, 67, 80));
  // A box thinner than a pixel still covers one.
  CHECK(gba_pixels(Box{0.999, 0.999, 0.0001, 0.0001}).area() == 1);
  CHECK(is_known_probe_kind("core.color_stats@1"));
  CHECK(!is_known_probe_kind("core.barcode@1"));
}

void check_template_match() {
  // A 240x160 gray frame with a 4x3 pattern (white, red, black stripes) at
  // pixel (200, 20).
  cv::Mat frame(160, 240, CV_8UC3, cv::Scalar(128, 128, 128));
  cv::Mat pattern(3, 4, CV_8UC3, cv::Scalar(255, 255, 255));
  pattern.row(1).setTo(cv::Scalar(0, 0, 255));
  pattern.row(2).setTo(cv::Scalar(0, 0, 0));
  pattern.copyTo(frame(cv::Rect(200, 20, 4, 3)));

  const cv::Rect right_top = gba_pixels(Box{0.5, 0.0, 0.5, 0.25});
  const TemplateMatch exact = template_match(frame, pattern, right_top);
  CHECK(near(exact.score, 0));
  CHECK(near(exact.x, 200) && near(exact.y, 20));

  // A box that misses the pattern: the best placement is all gray, so the
  // score is the pattern's mean squared distance from gray (128). Per row of
  // 4 pixels: white is 127 off in 3 channels, red 128, 128 and 127, black 128
  // in 3.
  const TemplateMatch miss =
      template_match(frame, pattern, gba_pixels(Box{0.0, 0.5, 0.5, 0.5}));
  const double off127 = 127.0 * 127.0;
  const double off128 = 128.0 * 128.0;
  const double expected = 4 *
                          (3 * off127 + (2 * off128 + off127) + 3 * off128) /
                          (12.0 * 3) / (255.0 * 255.0);
  CHECK(std::abs(miss.score - expected) < 1e-4);
  CHECK(miss.x >= 0 && miss.y >= 80);

  // A flat black template matches black exactly; TM_SQDIFF_NORMED would say 1.
  const cv::Mat black(3, 3, CV_8UC3, cv::Scalar(0, 0, 0));
  frame(cv::Rect(0, 0, 10, 10)).setTo(cv::Scalar(0, 0, 0));
  CHECK(near(
      template_match(frame, black, gba_pixels(Box{0.0, 0.0, 0.25, 0.25})).score,
      0));
  CHECK(is_known_probe_kind("core.template_match@1"));
}

// core.template_ncc@1 with a scale: a pattern drawn at twice the template's
// size matches exactly at scale 2, and only partly at 1.
void check_template_ncc_scale() {
  cv::Mat pattern(8, 8, CV_8UC3, cv::Scalar(40, 40, 40));
  pattern(cv::Rect(0, 0, 4, 4)).setTo(cv::Scalar(180, 180, 180));
  pattern(cv::Rect(4, 4, 4, 4)).setTo(cv::Scalar(120, 120, 120));
  pattern(cv::Rect(1, 5, 2, 2)).setTo(cv::Scalar(220, 220, 220));
  TemplateStore templates;
  std::vector<uchar> png;
  cv::imencode(".png", pattern, png);
  const auto hash = templates.add_png(std::string(png.begin(), png.end()));
  CHECK(hash.has_value());
  if (!hash) {
    return;
  }
  cv::Mat big;
  cv::resize(pattern, big, cv::Size(16, 16), 0, 0, cv::INTER_NEAREST);
  cv::Mat hd(1080, 1920, CV_8UC3, cv::Scalar(90, 90, 90));
  big.copyTo(hd(cv::Rect(960, 540, 16, 16)));
  const auto score_at = [&](double scale, double* x) {
    ProbeSpec spec{.id = "landmark",
                   .kind = std::string(kTemplateNccKind),
                   .box = Box{0.45, 0.45, 0.1, 0.1},
                   .delivery = "latest",
                   .template_hash = *hash,
                   .template_scale = scale};
    FrameProbe mapped =
        map_probe(spec, templates, native_switch_viewport(), 1920, 1080);
    CHECK(mapped.template_image.cols == static_cast<int>(8 * scale));
    const std::optional<ProbeResult> res = evaluate_probe(mapped, hd);
    const auto* ncc = res ? std::get_if<TemplateNcc>(&*res) : nullptr;
    CHECK(ncc != nullptr);
    if (ncc == nullptr) {
      return 0.0;
    }
    *x = ncc->x;
    return ncc->score;
  };
  double x_at_2 = 0;
  double x_at_1 = 0;
  const double at_2 = score_at(2.0, &x_at_2);
  const double at_1 = score_at(1.0, &x_at_1);
  CHECK(std::abs(at_2 - 1.0) < 1e-5 && near(x_at_2, 960.0 / 1920));
  CHECK(at_1 < 0.95);
}

void check_template_ncc() {
  // Grayscale zero-mean normalized cross-correlation (TM_CCOEFF_NORMED):
  // invariant to uniform brightness shift, -1 on inverted contrast, 0 on flat.
  cv::Mat pattern(4, 4, CV_8UC3, cv::Scalar(40, 40, 40));
  pattern(cv::Rect(0, 0, 2, 2)).setTo(cv::Scalar(180, 180, 180));
  pattern(cv::Rect(2, 2, 2, 2)).setTo(cv::Scalar(120, 120, 120));
  cv::Mat pattern_gray;
  cv::cvtColor(pattern, pattern_gray, cv::COLOR_BGR2GRAY);

  cv::Mat frame(20, 30, CV_8UC3, cv::Scalar(90, 90, 90));
  pattern.copyTo(frame(cv::Rect(12, 6, 4, 4)));
  const cv::Rect whole(0, 0, 30, 20);
  const TemplateNcc exact = template_ncc(frame, pattern_gray, whole);
  CHECK(std::abs(exact.score - 1.0) < 1e-5);
  CHECK(near(exact.x, 12) && near(exact.y, 6));

  // Brightness-shifted (+40): zero-mean NCC still scores ~1.0.
  cv::Mat shifted(20, 30, CV_8UC3, cv::Scalar(130, 130, 130));
  cv::Mat bright = pattern + cv::Scalar(40, 40, 40);
  bright.copyTo(shifted(cv::Rect(5, 8, 4, 4)));
  const TemplateNcc bright_match = template_ncc(shifted, pattern_gray, whole);
  CHECK(std::abs(bright_match.score - 1.0) < 1e-5);
  CHECK(near(bright_match.x, 5) && near(bright_match.y, 8));

  // Inverted pattern inside an exact-sized box scores ~-1.0.
  cv::Mat inverted(4, 4, CV_8UC3);
  cv::bitwise_not(pattern, inverted);
  const TemplateNcc inv = template_ncc(inverted, pattern_gray, cv::Rect(0, 0, 4, 4));
  CHECK(std::abs(inv.score + 1.0) < 1e-5);

  // Flat frame has zero variance -> finite 0.0.
  const cv::Mat flat(10, 10, CV_8UC3, cv::Scalar(100, 100, 100));
  const TemplateNcc zero = template_ncc(flat, pattern_gray, cv::Rect(0, 0, 10, 10));
  CHECK(near(zero.score, 0.0));
  CHECK(is_known_probe_kind("core.template_ncc@1"));

  // Through map_probe + evaluate_probe on native 1920x1080 viewport.
  TemplateStore templates;
  std::vector<uchar> png;
  cv::imencode(".png", pattern, png);
  const auto hash = templates.add_png(std::string(png.begin(), png.end()));
  CHECK(hash.has_value());
  if (hash) {
    cv::Mat hd(1080, 1920, CV_8UC3, cv::Scalar(90, 90, 90));
    pattern.copyTo(hd(cv::Rect(960, 540, 4, 4)));
    ProbeSpec spec{.id = "eye",
                   .kind = std::string(kTemplateNccKind),
                   .box = Box{0.45, 0.45, 0.1, 0.1},
                   .delivery = "every",
                   .template_hash = *hash};
    FrameProbe mapped =
        map_probe(spec, templates, native_switch_viewport(), 1920, 1080);
    const std::optional<ProbeResult> res = evaluate_probe(mapped, hd);
    CHECK(res.has_value());
    const auto* ncc = res ? std::get_if<TemplateNcc>(&*res) : nullptr;
    CHECK(ncc != nullptr && std::abs(ncc->score - 1.0) < 1e-5 &&
          near(ncc->x, 960.0 / 1920) && near(ncc->y, 540.0 / 1080));
  }
  check_template_ncc_scale();
}

void check_mask_match() {
  // Dark gray text on yellow, and the same word drawn blue on white: the ink
  // masks agree, so the mask score is 0 where the color score is not.
  const ColorRange dark_ink{{0, 0, 0}, {144, 144, 255}};
  cv::Mat frame(20, 40, CV_8UC3, cv::Scalar(198, 255, 255));
  frame(cv::Rect(10, 5, 2, 6)).setTo(cv::Scalar(99, 99, 99));
  frame(cv::Rect(14, 5, 3, 1)).setTo(cv::Scalar(99, 99, 99));
  cv::Mat word(8, 10, CV_8UC3, cv::Scalar(255, 255, 255));
  word(cv::Rect(2, 1, 2, 6)).setTo(cv::Scalar(240, 88, 40));
  word(cv::Rect(6, 1, 3, 1)).setTo(cv::Scalar(240, 88, 40));
  const cv::Rect whole(0, 0, 40, 20);
  const cv::Mat word_mask = ink_mask(word, dark_ink);
  CHECK(cv::countNonZero(word_mask) == 15);
  const TemplateMatch masked = mask_match(frame, word_mask, whole, dark_ink);
  CHECK(near(masked.score, 0) && near(masked.x, 8) && near(masked.y, 4));
  CHECK(template_match(frame, word, whole).score > 0.03);

  // One stroke pixel missing: 1 of the template's 80 pixels differs.
  frame.at<cv::Vec3b>(10, 11) = cv::Vec3b(198, 255, 255);
  CHECK(near(mask_match(frame, word_mask, whole, dark_ink).score, 1.0 / 80));
}

void check_skip_seams() {
  // A scaled mask's row: blank, a seam (half each game pixel), two ink pixels.
  // The box's binary mask agrees with every whole pixel; the seam alone costs
  // 128^2 / 255^2 of a pixel, unless it is left out.
  cv::Mat template_mask(1, 4, CV_8UC1, cv::Scalar(255));
  template_mask.at<std::uint8_t>(0, 0) = 0;
  template_mask.at<std::uint8_t>(0, 1) = 128;
  const cv::Mat whole = whole_pixels(template_mask);
  CHECK(whole.type() == CV_8UC1 && cv::countNonZero(whole) == 3 &&
        whole.at<std::uint8_t>(0, 1) == 0 && whole.at<std::uint8_t>(0, 2) == 1);
  const ColorRange dark{{0, 0, 0}, {90, 90, 90}};
  cv::Mat frame(1, 6, CV_8UC3, cv::Scalar(255, 255, 255));
  frame(cv::Rect(3, 0, 3, 1)).setTo(cv::Scalar(57, 57, 57));
  const cv::Rect box(1, 0, 4, 1);
  const double seam = 128.0 * 128 / (255.0 * 255);
  CHECK(near(mask_match(frame, template_mask, box, dark).score, seam / 4));
  const TemplateMatch skipped =
      mask_match(frame, template_mask, box, dark, whole);
  CHECK(near(skipped.score, 0) && near(skipped.x, 1));

  // A whole pixel that differs still counts, over the 3 compared.
  frame.at<cv::Vec3b>(0, 4) = cv::Vec3b(255, 255, 255);
  CHECK(
      near(mask_match(frame, template_mask, box, dark, whole).score, 1.0 / 3));
}

void check_color_count() {
  // A 10x10 frame: gray, with 5 pixels of dark red (200, 40, 30) and 5 of
  // bright red (250, 60, 50) in the top row.
  cv::Mat frame(10, 10, CV_8UC3, cv::Scalar(128, 128, 128));
  frame(cv::Rect(0, 0, 5, 1)).setTo(cv::Scalar(30, 40, 200));
  frame(cv::Rect(5, 0, 5, 1)).setTo(cv::Scalar(50, 60, 250));
  const cv::Rect whole(0, 0, 10, 10);

  const ColorCount reds =
      color_count(frame, whole, ColorRange{{160, 0, 0}, {255, 120, 120}});
  CHECK(near(reds.fraction, 0.1));
  CHECK(reds.mean && near((*reds.mean)[0], 225) && near((*reds.mean)[1], 50) &&
        near((*reds.mean)[2], 40));

  // The range is inclusive at both ends: exactly the bright red.
  const ColorCount bright =
      color_count(frame, whole, ColorRange{{250, 60, 50}, {250, 60, 50}});
  CHECK(near(bright.fraction, 0.05));
  CHECK(bright.mean && near((*bright.mean)[0], 250));

  const ColorCount none =
      color_count(frame, whole, ColorRange{{0, 200, 0}, {255, 255, 255}});
  CHECK(near(none.fraction, 0) && !none.mean);
  CHECK(is_known_probe_kind("core.color_count@1"));
}

void check_viewport() {
  // A 1920x1080 capture with the 240x160 picture inside side bars, as the
  // Switch's GBA app shows it.
  const Viewport switch_capture = nso_gba_viewport();
  const Box whole = picture_box_to_frame(switch_capture, Box{0, 0, 1, 1});
  CHECK(box_to_pixels(whole, 1920, 1080) == cv::Rect(180, 5, 1560, 1040));
  const Box right_half =
      picture_box_to_frame(switch_capture, Box{0.5, 0, 0.5, 1});
  CHECK(box_to_pixels(right_half, 1920, 1080) == cv::Rect(960, 5, 780, 1040));
  CHECK(near(frame_x_to_picture(switch_capture, 960.0 / 1920), 0.5));
  CHECK(near(frame_y_to_picture(switch_capture, 5.0 / 1080), 0));

  // 6.5 frame pixels per game pixel each way.
  CHECK(template_size_in_frame(switch_capture, cv::Size(4, 2), 1920, 1080) ==
        cv::Size(26, 13));
  const Viewport mgba{Box{0, 0, 1, 1}, 240, 160};
  CHECK(template_size_in_frame(mgba, cv::Size(4, 2), 240, 160) ==
        cv::Size(4, 2));

  // INTER_AREA: at a whole scale every game pixel becomes a block.
  cv::Mat pattern(1, 2, CV_8UC3, cv::Scalar(0, 0, 0));
  pattern.at<cv::Vec3b>(0, 1) = cv::Vec3b(255, 255, 255);
  const cv::Mat doubled = scale_template(pattern, cv::Size(4, 2));
  CHECK(doubled.at<cv::Vec3b>(1, 1) == cv::Vec3b(0, 0, 0));
  CHECK(doubled.at<cv::Vec3b>(1, 2) == cv::Vec3b(255, 255, 255));

  CHECK(parse_box("0.09375,0.00462963,0.8125,0.962963").has_value());
  CHECK(!parse_box("0.5,0,0.6,1"));  // past the right edge
  CHECK(!parse_box("0,0,1"));
  CHECK(!parse_box("0,0,1,1,"));
}

// A --viewport value, as the daemon and probe_images take it: a name is the
// whole viewport, x,y,w,h moves the base's picture and keeps its game size.
void check_parse_viewport() {
  const Viewport base{Box{0, 0, 1, 1}, 240, 160};
  const std::optional<Viewport> native = parse_viewport("native", base);
  CHECK(native && native->game_width == 1920 && native->game_height == 1080 &&
        native->picture.w == 1);
  const std::optional<Viewport> gba = parse_viewport("nso-gba", base);
  CHECK(gba && gba->picture.x == nso_gba_viewport().picture.x);
  const std::optional<Viewport> moved = parse_viewport("0.125,0,0.75,1", base);
  CHECK(moved && moved->picture.x == 0.125 && moved->picture.w == 0.75 &&
        moved->game_width == 240 && moved->game_height == 160);
  CHECK(!parse_viewport("gba", base));
  CHECK(!parse_viewport("0.5,0,0.6,1", base));
  CHECK(!parse_viewport("", base));
}

// A full-screen Switch game: boxes are fractions of the whole 1920x1080
// frame (the fork's ImageFloatBox) and templates are 1080p crops, matched at
// their own size.
void check_native_viewport() {
  const Viewport native = native_switch_viewport();
  CHECK(box_to_pixels(picture_box_to_frame(native, Box{0, 0, 1, 1}), 1920,
                      1080) == cv::Rect(0, 0, 1920, 1080));
  CHECK(template_size_in_frame(native, cv::Size(60, 40), 1920, 1080) ==
        cv::Size(60, 40));
  CHECK(named_viewport("native").has_value() &&
        named_viewport("native")->game_width == 1920 &&
        named_viewport("native")->game_height == 1080);
  CHECK(named_viewport("nso-gba").has_value() &&
        named_viewport("nso-gba")->game_width == 240);
  CHECK(!named_viewport("gba"));

  // A gray 1920x1080 frame: a 60x40 striped pattern at pixel (1500, 900) and
  // a red 192x108 block in the top-left corner.
  cv::Mat frame(1080, 1920, CV_8UC3, cv::Scalar(128, 128, 128));
  cv::Mat pattern(40, 60, CV_8UC3, cv::Scalar(255, 255, 255));
  pattern.rowRange(10, 20).setTo(cv::Scalar(0, 0, 255));
  pattern.rowRange(20, 30).setTo(cv::Scalar(0, 0, 0));
  pattern.copyTo(frame(cv::Rect(1500, 900, 60, 40)));
  frame(cv::Rect(0, 0, 192, 108)).setTo(cv::Scalar(0, 0, 255));

  TemplateStore templates;
  std::vector<uchar> png;
  cv::imencode(".png", pattern, png);
  const auto hash = templates.add_png(std::string(png.begin(), png.end()));
  CHECK(hash.has_value());
  if (!hash) {
    return;
  }
  ProbeSpec match{.id = "corner",
                  .kind = std::string(kTemplateMatchKind),
                  .box = Box{0.75, 0.8, 0.2, 0.15},
                  .template_hash = *hash};
  FrameProbe mapped = map_probe(match, templates, native, 1920, 1080);
  CHECK(mapped.pixels == cv::Rect(1440, 864, 384, 162));
  CHECK(mapped.template_image.size() == cv::Size(60, 40));
  const std::optional<ProbeResult> matched = evaluate_probe(mapped, frame);
  CHECK(matched.has_value());
  const auto* found = matched ? std::get_if<TemplateMatch>(&*matched) : nullptr;
  CHECK(found != nullptr && near(found->score, 0) &&
        near(found->x, 1500.0 / 1920) && near(found->y, 900.0 / 1080));

  // The GBA viewport would scale the same template 6.5 times, past its box.
  bool too_big = false;
  try {
    map_probe(match, templates, nso_gba_viewport(), 1920, 1080);
  } catch (const RpcError& error) {
    too_big = error.code() == kInvalidParams;
  }
  CHECK(too_big);

  ProbeSpec red{.id = "red",
                .kind = std::string(kColorCountKind),
                .box = Box{0, 0, 0.2, 0.2},
                .color_range = ColorRange{{200, 0, 0}, {255, 60, 60}}};
  FrameProbe red_mapped = map_probe(red, templates, native, 1920, 1080);
  CHECK(red_mapped.pixels == cv::Rect(0, 0, 384, 216));
  const std::optional<ProbeResult> counted = evaluate_probe(red_mapped, frame);
  CHECK(counted.has_value());
  const auto* count = counted ? std::get_if<ColorCount>(&*counted) : nullptr;
  CHECK(count != nullptr && near(count->fraction, 0.25));
}

void check_base64() {
  CHECK(decode_base64("") == std::string());
  CHECK(decode_base64("TWFu") == std::string("Man"));
  CHECK(decode_base64("TWE=") == std::string("Ma"));
  CHECK(decode_base64("TQ==") == std::string("M"));
  CHECK(decode_base64("/+8=") == std::string("\xff\xef"));
  CHECK(!decode_base64("TWF"));       // not a multiple of 4
  CHECK(!decode_base64("TW=u"));      // '=' inside
  CHECK(!decode_base64("TQ==TWFu"));  // padding before the end
  CHECK(!decode_base64("T!Fu"));
  CHECK(encode_base64("") == std::string());
  CHECK(encode_base64("Man") == std::string("TWFu"));
  CHECK(encode_base64("Ma") == std::string("TWE="));
  CHECK(encode_base64("M") == std::string("TQ=="));
  CHECK(encode_base64("\xff\xef") == std::string("/+8="));
}

void check_gray_pixels() {
  // A 1080p frame, one game pixel per frame pixel: the box's pixels come back
  // as they are, in BGR2GRAY, row by row.
  cv::Mat hd(1080, 1920, CV_8UC3, cv::Scalar(90, 90, 90));
  hd(cv::Rect(961, 541, 1, 1)).setTo(cv::Scalar(255, 255, 255));
  hd(cv::Rect(962, 540, 1, 1)).setTo(cv::Scalar(0, 0, 255));  // red
  ProbeSpec spec{.id = "eye.capture",
                 .kind = std::string(kGrayPixelsKind),
                 .box = Box{960.0 / 1920, 540.0 / 1080, 4.0 / 1920, 3.0 / 1080},
                 .delivery = "every"};
  CHECK(is_known_probe_kind("core.gray_pixels@1"));
  TemplateStore templates;
  FrameProbe native =
      map_probe(spec, templates, native_switch_viewport(), 1920, 1080);
  const std::optional<ProbeResult> result = evaluate_probe(native, hd);
  CHECK(result.has_value());
  const auto* gray = result ? std::get_if<GrayPixels>(&*result) : nullptr;
  CHECK(gray != nullptr && gray->width == 4 && gray->height == 3 &&
        gray->pixels.size() == 12);
  if (gray != nullptr && gray->pixels.size() == 12) {
    const auto at = [&](std::size_t x, std::size_t y) {
      return static_cast<unsigned char>(gray->pixels[y * 4 + x]);
    };
    CHECK(at(0, 0) == 90 && at(1, 1) == 255 && at(2, 0) == 76);
  }

  // Half-size capture of a 1920x1080 game: the box comes back in game pixels.
  cv::Mat half(540, 960, CV_8UC3, cv::Scalar(30, 30, 30));
  half(cv::Rect(480, 270, 2, 2)).setTo(cv::Scalar(200, 200, 200));
  spec.box = Box{0.5, 0.5, 8.0 / 1920, 8.0 / 1080};
  FrameProbe scaled =
      map_probe(spec, templates, native_switch_viewport(), 960, 540);
  const std::optional<ProbeResult> up = evaluate_probe(scaled, half);
  CHECK(up.has_value());
  const auto* game = up ? std::get_if<GrayPixels>(&*up) : nullptr;
  CHECK(game != nullptr && game->width == 8 && game->height == 8 &&
        game->pixels.size() == 64);

  // A scale shrinks the game pixels (INTER_AREA): a 1920x480 band at 1/12 is
  // 160x40, a 12x12 white block one white pixel.
  cv::Mat band(1080, 1920, CV_8UC3, cv::Scalar(0, 0, 0));
  band(cv::Rect(120, 24, 12, 12)).setTo(cv::Scalar(255, 255, 255));
  spec.box = Box{0.0, 0.0, 1.0, 480.0 / 1080};
  spec.pixels_scale = 1.0 / 12;
  FrameProbe shrunk =
      map_probe(spec, templates, native_switch_viewport(), 1920, 1080);
  const std::optional<ProbeResult> small = evaluate_probe(shrunk, band);
  const auto* far = small ? std::get_if<GrayPixels>(&*small) : nullptr;
  CHECK(far != nullptr && far->width == 160 && far->height == 40 &&
        far->pixels.size() == 6400);
  if (far != nullptr && far->pixels.size() == 6400) {
    CHECK(static_cast<unsigned char>(far->pixels[(2 * 160) + 10]) == 255);
    CHECK(static_cast<unsigned char>(far->pixels[(2 * 160) + 11]) == 0);
  }
}

void check_schedule() {
  InputSchedule schedule(59.7275);
  // The golden batch: Start 100 ms + 100 ms cooldown, then wait 250 ms.
  InputCommand start;
  start.buttons = 8;
  start.hold_ms = 100;
  start.cooldown_ms = 100;
  InputCommand wait;
  wait.wait_ms = 250;
  wait.is_wait = true;
  CHECK(schedule.submit("b1", {start, wait}, 1203) == 1203);
  CHECK(schedule.mask_at(1202) == 0);
  CHECK(schedule.mask_at(1203) == 8);
  CHECK(schedule.mask_at(1208) == 8);
  CHECK(schedule.mask_at(1209) == 0);
  // A second batch queues after the first one ends (frame 1230).
  InputCommand b;
  b.buttons = 2;  // GBA B, 0 ms
  CHECK(schedule.submit("b2", {b}, 1205) == 1230);
  CHECK(schedule.mask_at(1230) == 2);  // a 0 ms press still lasts one frame
  CHECK(schedule.mask_at(1231) == 0);
  CHECK(schedule.take_finished(1229).empty());
  const auto done = schedule.take_finished(1231);
  CHECK(done.size() == 2 && done[0].batch_id == "b1" && done[0].seq == 1230);
  CHECK(done.size() == 2 && done[1].batch_id == "b2" && done[1].seq == 1231);
  CHECK(schedule.empty());
}

// Deterministic broadband textured BGR frame for phaseCorrelate tests.
cv::Mat textured_frame(int width, int height, std::uint64_t seed) {
  cv::Mat gray(height, width, CV_8UC1);
  cv::RNG rng(seed);
  rng.fill(gray, cv::RNG::UNIFORM, 30, 225);
  cv::GaussianBlur(gray, gray, cv::Size(5, 5), 1.2);
  cv::Mat bgr;
  cv::cvtColor(gray, bgr, cv::COLOR_GRAY2BGR);
  return bgr;
}

cv::Mat translate_frame(const cv::Mat& src, double dx_px, double dy_px) {
  const cv::Matx23d m(1.0, 0.0, dx_px, 0.0, 1.0, dy_px);
  cv::Mat dst;
  cv::warpAffine(src, dst, m, src.size(), cv::INTER_LINEAR, cv::BORDER_WRAP);
  return dst;
}

cv::Mat zoom_frame(const cv::Mat& src, double factor) {
  const double cx = src.cols * 0.5;
  const double cy = src.rows * 0.5;
  const cv::Matx23d m(factor, 0.0, cx * (1.0 - factor), 0.0, factor,
                      cy * (1.0 - factor));
  cv::Mat dst;
  cv::warpAffine(src, dst, m, src.size(), cv::INTER_LINEAR,
                 cv::BORDER_REFLECT_101);
  return dst;
}

void check_motion_flow() {
  CHECK(is_known_probe_kind(kMotionFlowKind));
  constexpr int kWidth = 320;
  constexpr int kHeight = 240;
  const Viewport viewport{Box{0, 0, 1, 1}, kWidth, kHeight};
  TemplateStore templates;

  const cv::Mat base = textured_frame(kWidth, kHeight, 0xC0FFEE1234ULL);

  // 1. Static & pure translation across scales (1.0 and 0.5), with cells.
  for (const double scale : {1.0, 0.5}) {
    ProbeSpec spec{.id = "flow",
                   .kind = std::string(kMotionFlowKind),
                   .box = Box{0.0, 0.0, 1.0, 1.0},
                   .delivery = "latest",
                   .motion_flow = MotionFlowSpec{
                       scale, MotionFlowGrid{2, 2}, 0.0, true}};
    FrameProbe mapped = map_probe(spec, templates, viewport, kWidth, kHeight);

    // First frame: warm-up reading.
    const std::optional<ProbeResult> first = evaluate_probe(mapped, base, 100.0);
    CHECK(first.has_value());
    const auto* w = first ? std::get_if<MotionFlowResult>(&*first) : nullptr;
    CHECK(w != nullptr && w->dt_ms == 0.0 && w->response == 0.0 &&
          w->speed == 0.0 && w->dx == 0.0 && w->dy == 0.0 && w->cells &&
          w->cells->size() == 4);

    // Identical second frame: zero motion, high response.
    const std::optional<ProbeResult> still = evaluate_probe(mapped, base, 120.0);
    CHECK(still.has_value());
    const auto* s = still ? std::get_if<MotionFlowResult>(&*still) : nullptr;
    CHECK(s != nullptr && near(s->dt_ms, 20.0) && std::abs(s->dx) < 1e-4 &&
          std::abs(s->dy) < 1e-4 && s->speed < 1e-4 && s->response > 0.8);

    // Pure translation: image content shifted right by +6 px, down by -4 px.
    const cv::Mat shifted = translate_frame(base, 6.0, -4.0);
    const std::optional<ProbeResult> moved =
        evaluate_probe(mapped, shifted, 153.333);
    CHECK(moved.has_value());
    const auto* m = moved ? std::get_if<MotionFlowResult>(&*moved) : nullptr;
    const double expected_dx = 6.0 / kWidth;
    const double expected_dy = -4.0 / kHeight;
    const double expected_speed = std::hypot(expected_dx, expected_dy);
    CHECK(m != nullptr && std::abs(m->dx - expected_dx) < 0.004 &&
          std::abs(m->dy - expected_dy) < 0.004 &&
          std::abs(m->speed - expected_speed) < 0.004 &&
          m->coherence > 0.95 && m->response > 0.3 &&
          std::abs(m->dt_ms - 33.333) < 1e-3 && m->cells &&
          m->cells->size() == 4);

    // Lifecycle: reset_probe_state makes the next frame a warm-up again.
    reset_probe_state(mapped);
    const std::optional<ProbeResult> after_reset =
        evaluate_probe(mapped, base, 200.0);
    const auto* ar =
        after_reset ? std::get_if<MotionFlowResult>(&*after_reset) : nullptr;
    CHECK(ar != nullptr && ar->dt_ms == 0.0 && ar->response == 0.0);
  }

  // 2. Radial zoom (expansion) on 2x2 grid: div > 0, speed > 0, median dx/dy ~ 0.
  {
    ProbeSpec spec{.id = "zoom",
                   .kind = std::string(kMotionFlowKind),
                   .box = Box{0.0, 0.0, 1.0, 1.0},
                   .delivery = "latest",
                   .motion_flow = MotionFlowSpec{
                       1.0, MotionFlowGrid{2, 2}, 0.0, false}};
    FrameProbe mapped = map_probe(spec, templates, viewport, kWidth, kHeight);
    CHECK(evaluate_probe(mapped, base, 0.0).has_value());
    const cv::Mat expanded = zoom_frame(base, 1.08);
    const std::optional<ProbeResult> res =
        evaluate_probe(mapped, expanded, 33.0);
    const auto* r = res ? std::get_if<MotionFlowResult>(&*res) : nullptr;
    CHECK(r != nullptr && r->div > 0.02 && r->speed > 0.01 &&
          std::abs(r->dx) < 0.01 && std::abs(r->dy) < 0.01 && !r->cells);
  }

  // 3. Flat black fade & uncorrelated noise: response drops near 0.
  {
    ProbeSpec spec{.id = "fade",
                   .kind = std::string(kMotionFlowKind),
                   .box = Box{0.0, 0.0, 1.0, 1.0},
                   .delivery = "latest",
                   .motion_flow = MotionFlowSpec{
                       1.0, MotionFlowGrid{2, 2}, 0.0, false}};
    FrameProbe mapped = map_probe(spec, templates, viewport, kWidth, kHeight);
    CHECK(evaluate_probe(mapped, base, 0.0).has_value());
    const cv::Mat black(kHeight, kWidth, CV_8UC3, cv::Scalar(0, 0, 0));
    const std::optional<ProbeResult> fade_res =
        evaluate_probe(mapped, black, 16.0);
    const auto* f =
        fade_res ? std::get_if<MotionFlowResult>(&*fade_res) : nullptr;
    CHECK(f != nullptr && f->response < 0.15);

    const cv::Mat noise = textured_frame(kWidth, kHeight, 0xDEADBEEF5678ULL);
    CHECK(evaluate_probe(mapped, base, 32.0).has_value());
    const std::optional<ProbeResult> noise_res =
        evaluate_probe(mapped, noise, 48.0);
    const auto* n =
        noise_res ? std::get_if<MotionFlowResult>(&*noise_res) : nullptr;
    CHECK(n != nullptr && n->response < 0.25);
  }

  // 4. Single corrupted cell (1 of 4 shifted oppositely): median preserves bg.
  {
    ProbeSpec spec{.id = "outlier",
                   .kind = std::string(kMotionFlowKind),
                   .box = Box{0.0, 0.0, 1.0, 1.0},
                   .delivery = "latest",
                   .motion_flow = MotionFlowSpec{
                       1.0, MotionFlowGrid{2, 2}, 0.0, false}};
    FrameProbe mapped = map_probe(spec, templates, viewport, kWidth, kHeight);
    CHECK(evaluate_probe(mapped, base, 0.0).has_value());
    cv::Mat moved = translate_frame(base, 6.0, 0.0);
    const cv::Mat opposite = translate_frame(base, -8.0, 0.0);
    // Corrupt top-left quadrant (1 of 4 cells).
    opposite(cv::Rect(0, 0, kWidth / 2, kHeight / 2))
        .copyTo(moved(cv::Rect(0, 0, kWidth / 2, kHeight / 2)));
    const std::optional<ProbeResult> res = evaluate_probe(mapped, moved, 33.0);
    const auto* r = res ? std::get_if<MotionFlowResult>(&*res) : nullptr;
    CHECK(r != nullptr && std::abs(r->dx - (6.0 / kWidth)) < 0.005);
  }

  // 5. min_dt_ms stride: skips frames until elapsed >= min_dt_ms.
  {
    ProbeSpec spec{.id = "stride",
                   .kind = std::string(kMotionFlowKind),
                   .box = Box{0.0, 0.0, 1.0, 1.0},
                   .delivery = "latest",
                   .motion_flow = MotionFlowSpec{
                       1.0, MotionFlowGrid{2, 2}, 60.0, false}};
    FrameProbe mapped = map_probe(spec, templates, viewport, kWidth, kHeight);
    CHECK(evaluate_probe(mapped, base, 100.0).has_value());
    const cv::Mat shifted = translate_frame(base, 6.0, 0.0);
    CHECK(!evaluate_probe(mapped, shifted, 120.0).has_value());
    CHECK(!evaluate_probe(mapped, shifted, 150.0).has_value());
    const std::optional<ProbeResult> res =
        evaluate_probe(mapped, shifted, 165.0);
    CHECK(res.has_value());
    const auto* r = res ? std::get_if<MotionFlowResult>(&*res) : nullptr;
    CHECK(r != nullptr && near(r->dt_ms, 65.0) &&
          std::abs(r->dx - (6.0 / kWidth)) < 0.004);
  }

  // 6. Validation: cell smaller than 16x16 fails fast with kInvalidParams.
  {
    ProbeSpec tiny{.id = "tiny",
                   .kind = std::string(kMotionFlowKind),
                   .box = Box{0.0, 0.0, 0.1, 0.1},
                   .delivery = "latest",
                   .motion_flow = MotionFlowSpec{
                       0.25, MotionFlowGrid{2, 2}, 0.0, false}};
    bool rejected = false;
    try {
      map_probe(tiny, templates, viewport, kWidth, kHeight);
    } catch (const RpcError& error) {
      rejected = error.code() == kInvalidParams;
    }
    CHECK(rejected);
  }

  // 7. decode_subscribe validation errors for core.motion_flow@1.
  const auto expect_invalid = [](const std::string& json_text) {
    bool rejected = false;
    try {
      const Request req = decode_request(parse_message(json_text));
      (void)decode_subscribe(req.params);
    } catch (const RpcError& error) {
      rejected = error.code() == kInvalidParams;
    }
    CHECK(rejected);
  };
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","scale":0.0}]}})");
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","scale":1.5}]}})");
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","grid":{"cols":0,"rows":2}}]}})");
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","grid":{"cols":2,"rows":5}}]}})");
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","min_dt_ms":-1.0}]}})");
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.motion_flow@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","include_cells":"yes"}]}})");
  expect_invalid(
      R"({"jsonrpc":"2.0","id":1,"method":"subscribe","params":{"probes":[{"id":"bad","kind":"core.color_stats@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","scale":0.25}]}})");
}

// Dynamic resize/crop (ViewBackend): ensure_probe_mapped remaps probes when
// frame dimensions shrink (preventing cv::Exception) or grow (keeping coords
// aligned).
void check_remap_on_resize() {
  ProbeSpec spec;
  spec.id = "br";
  spec.kind = "core.color_stats@1";
  spec.box = Box{0.5, 0.5, 0.5, 0.5};
  TemplateStore templates;
  Viewport vp{Box{0, 0, 1, 1}, 1920, 1080};
  FrameProbe probe = map_probe(spec, templates, vp, 1920, 1080);

  // Shrink to 960x540 with green bottom-right quadrant (BGR = 0, 200, 0).
  cv::Mat small(540, 960, CV_8UC3, cv::Scalar(0, 0, 0));
  small(cv::Rect(480, 270, 480, 270)).setTo(cv::Scalar(0, 200, 0));
  Viewport small_vp{Box{0, 0, 1, 1}, 960, 540};
  CHECK(ensure_probe_mapped(probe, templates, small_vp, small));
  CHECK(probe.pixels == cv::Rect(480, 270, 480, 270));
  const auto r1 = evaluate_probe(probe, small);
  CHECK(r1.has_value());
  if (r1) {
    const auto* stats = std::get_if<ColorStats>(&*r1);
    CHECK(stats != nullptr && stats->mean[1] > 199.0 && stats->mean[0] < 1.0);
  }

  // Grow to 1280x720 with red bottom-right quadrant (BGR = 0, 0, 220).
  cv::Mat grown(720, 1280, CV_8UC3, cv::Scalar(0, 0, 0));
  grown(cv::Rect(640, 360, 640, 360)).setTo(cv::Scalar(0, 0, 220));
  Viewport grown_vp{Box{0, 0, 1, 1}, 1280, 720};
  CHECK(ensure_probe_mapped(probe, templates, grown_vp, grown));
  CHECK(probe.pixels == cv::Rect(640, 360, 640, 360));
  const auto r2 = evaluate_probe(probe, grown);
  CHECK(r2.has_value());
  if (r2) {
    const auto* stats = std::get_if<ColorStats>(&*r2);
    CHECK(stats != nullptr && stats->mean[0] > 219.0 && stats->mean[1] < 1.0);
  }
}

}  // namespace

int main() {
  check_color_stats();
  check_template_match();
  check_template_ncc();
  check_mask_match();
  check_skip_seams();
  check_color_count();
  check_viewport();
  check_native_viewport();
  check_parse_viewport();
  check_base64();
  check_gray_pixels();
  check_motion_flow();
  check_remap_on_resize();
  check_schedule();
  return TEST_RESULT();
}
