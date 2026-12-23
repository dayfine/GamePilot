// The Switch's GBA picture sits where nso_gba_viewport() says on every FRLG
// capture of the lab's (src/games/pokemon/frlg/readers/test/images/*/switch),
// and the check refuses frames it does not fit: a capture of another game and
// the picture shifted by a few game pixels.

#include "switch_geometry.h"

#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <string>
#include <vector>

#include "check.h"

using namespace gamepilot;

namespace {

const std::string kDir = GAMEPILOT_SWITCH_CAPTURES_DIR;

// The FRLG captures (pc_box/.../pc6_n.png is a BDSP frame).
const std::vector<std::string> kFrlgCaptures = {
    "pc_box/deposit/switch/pc-deposit-20261102/pc10_b2.png",
    "pc_box/deposit/switch/pc-deposit-20261102/pc6_box.png",
    "pc_box/deposit/switch/pc-deposit-20261102/pc7_sub.png",
    "pc_box/deposit/switch/pc-deposit-20261102/pr6_start.png",
    "pc_box/deposit/switch/pc-deposit-20261102/sv3_start.png",
    "pc_box/deposit/switch/pc-deposit-20261102/sv4_q1.png",
    "summary/switch/summary-20261102/sm3_party.png",
    "summary/switch/summary-20261102/sm3_s1.png",
    "summary/switch/summary-20261102/sm3_s2.png",
    "summary/switch/summary-20261102/sm3_s3.png",
    "summary/switch/summary-20261102/sm3_s3a.png",
    "summary/switch/summary-20261102/sm3_sub.png",
    "bag/switch/tmcase/01-bag-items.png",
    "bag/switch/tmcase/02-bag-key-items.png",
    "bag/switch/tmcase/03-key-items-tmcase-selected.png",
    "bag/switch/tmcase/04-tmcase-after-A.png",
    "bag/switch/tmcase/05-tmcase-list.png",
    "bag/switch/tmcase/07-tm-use-party.png",
    "bag/switch/tmcase/12-forget-move-list.png",
    "bag/switch/tmcase/16-summary-moves-after-teach.png",
    // A small room, black all round it (bring-up at mg-06's end).
    "run_sweeps/switch/console-b-20261124/dark-room-dept-store.png",
};

// The picture is 1560 x 1040 at (180, 5) of a 1080p frame: 6.5 frame pixels
// per game pixel.
void check_viewport_pixels() {
  const Viewport viewport = nso_gba_viewport();
  const cv::Rect picture = box_to_pixels(viewport.picture, 1920, 1080);
  CHECK(picture == cv::Rect(180, 5, 1560, 1040));
  CHECK(viewport.game_width == 240 && viewport.game_height == 160);
}

void check_frlg_captures() {
  const Box picture = nso_gba_viewport().picture;
  for (const std::string& name : kFrlgCaptures) {
    const cv::Mat frame = cv::imread(kDir + "/" + name);
    CHECK(frame.cols == 1920 && frame.rows == 1080);
    const GeometryCheck check = check_geometry(frame, picture);
    if (!check.ok) {
      std::fprintf(stderr, "%s: %s\n", name.c_str(), describe(check).c_str());
    }
    CHECK(check.ok);
  }
}

void check_wrong_geometry() {
  const Box picture = nso_gba_viewport().picture;
  // A BDSP frame fills the whole frame.
  const cv::Mat bdsp =
      cv::imread(kDir + "/pc_box/deposit/switch/pc-deposit-20261102/pc6_n.png");
  CHECK(!check_geometry(bdsp, picture).ok);
  // The FRLG picture moved 3 game pixels (20 frame pixels) right.
  const cv::Mat frame =
      cv::imread(kDir + "/bag/switch/tmcase/01-bag-items.png");
  cv::Mat shifted = cv::Mat::zeros(frame.size(), frame.type());
  frame(cv::Rect(0, 0, 1900, 1080))
      .copyTo(shifted(cv::Rect(20, 0, 1900, 1080)));
  CHECK(!check_geometry(shifted, picture).ok);
  // The picture shrunk to 40% inside the box: mostly dark, refused.
  const cv::Rect box = box_to_pixels(picture, 1920, 1080);
  cv::Mat small;
  cv::resize(frame(box), small, cv::Size(), 0.4, 0.4);
  cv::Mat shrunk = cv::Mat::zeros(frame.size(), frame.type());
  small.copyTo(shrunk(cv::Rect(box.x + (box.width - small.cols) / 2,
                               box.y + (box.height - small.rows) / 2,
                               small.cols, small.rows)));
  CHECK(!check_geometry(shrunk, picture).ok);
  // Nothing on screen.
  CHECK(
      !check_geometry(cv::Mat::zeros(frame.size(), frame.type()), picture).ok);
}

// Plays `frames` once, then ends.
class ListSource : public FrameSource {
 public:
  explicit ListSource(std::vector<cv::Mat> frames)
      : frames_(std::move(frames)) {}

  bool read(cv::Mat& frame) override {
    if (next_ >= frames_.size()) {
      return false;
    }
    frame = frames_[next_++].clone();
    return true;
  }

  double frame_rate() const override { return 60.0; }

 private:
  std::vector<cv::Mat> frames_;
  std::size_t next_ = 0;
};

// Console B's card, 2026-12-23: the picture drawn right, and other tiles in
// the bar under it, for one frame.
void check_torn_frame_is_read_past() {
  const Box picture = nso_gba_viewport().picture;
  const cv::Mat good = cv::imread(kDir + "/bag/switch/tmcase/01-bag-items.png");
  cv::Mat torn = good.clone();
  torn(cv::Rect(180, 1045, 1560, 35)).setTo(cv::Scalar(120, 160, 140));
  CHECK(!check_geometry(torn, picture).ok);

  int rereads = -1;
  ListSource recovers({torn, good, good});
  cv::Mat frame = torn.clone();
  CHECK(check_live_geometry(recovers, frame, picture, 5, &rereads).ok);
  CHECK(rereads == 2);
  CHECK(cv::norm(frame, good, cv::NORM_INF) == 0);

  // A frame that fits is not read past.
  ListSource unread({torn});
  frame = good.clone();
  CHECK(check_live_geometry(unread, frame, picture, 5, &rereads).ok);
  CHECK(rereads == 0);

  // Wrong in every frame: refused after the limit.
  ListSource wrong(std::vector<cv::Mat>(10, torn));
  frame = torn.clone();
  CHECK(!check_live_geometry(wrong, frame, picture, 5, &rereads).ok);
  CHECK(rereads == 5);

  // The source ends first: refused on the last frame there was.
  ListSource ends({torn});
  frame = torn.clone();
  CHECK(!check_live_geometry(ends, frame, picture, 5, &rereads).ok);
  CHECK(rereads == 1);
}

// A saved frame reads back pixel for pixel: the file is the PNG's bytes, with
// no text-file BOM or line-ending changes (#72's --capture-check wrote both).
void check_save_png_round_trip() {
  cv::Mat frame(64, 64, CV_8UC3);
  cv::randu(frame, cv::Scalar::all(0), cv::Scalar::all(255));
  const std::string path =
      std::string(GAMEPILOT_TEST_OUTPUT_DIR) + "/save_png_test.png";
  save_png(path, frame);
  const cv::Mat read = cv::imread(path, cv::IMREAD_COLOR);
  CHECK(!read.empty() && read.size() == frame.size() &&
        cv::norm(read, frame, cv::NORM_INF) == 0);
}

}  // namespace

int main() {
  check_save_png_round_trip();
  check_viewport_pixels();
  check_frlg_captures();
  check_wrong_geometry();
  check_torn_frame_is_read_past();
  return TEST_RESULT();
}
