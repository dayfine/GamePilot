// core.camera_place@1 against cameras of known place: scattered points with
// made-up descriptors seen by turned cameras, and drawn pictures of a wall
// through the whole probe, read at once and by the worker; and a server that
// stops while a picture is being read.

#include "camera_place.h"

#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <future>
#include <iterator>
#include <memory>
#include <numbers>
#include <opencv2/calib3d.hpp>
#include <opencv2/imgproc.hpp>
#include <optional>
#include <string>
#include <thread>
#include <utility>
#include <variant>
#include <vector>

#include "camera_place_worker.h"
#include "check.h"
#include "fake_console.h"
#include "net.h"
#include "probe_evaluation.h"
#include "rpc.h"
#include "server.h"
#include "switch_backend.h"

using namespace gamepilot;

namespace {

constexpr int kWidth = 640;
constexpr int kHeight = 360;
constexpr double kFocal = 420;  // pixels
constexpr double kRadians = std::numbers::pi / 180;
constexpr int kDescriptor = 128;
constexpr double kWallAhead = 8;

struct TrueCamera {
  double yaw = 0;
  double tilt = 0;
  cv::Vec3d place;
};

struct Axes {
  cv::Vec3d right;
  cv::Vec3d down;
  cv::Vec3d ahead;
};

// Written from what the angles mean, not from the reader's rotations: yaw
// turns `ahead` to the right, tilt turns it down, `right` stays level.
Axes axes_of(const TrueCamera& camera) {
  const double yaw = camera.yaw * kRadians;
  const double tilt = camera.tilt * kRadians;
  Axes axes;
  axes.ahead = {std::cos(tilt) * std::sin(yaw), std::sin(tilt),
                std::cos(tilt) * std::cos(yaw)};
  axes.right = {std::cos(yaw), 0, -std::sin(yaw)};
  axes.down = axes.ahead.cross(axes.right);
  return axes;
}

CameraPlaceSpec make_spec() {
  CameraPlaceSpec spec;
  spec.focal = kFocal / kWidth;
  return spec;
}

struct Scatter {
  PointMap map;
  PictureFeatures seen;
};

// `count` points before the camera, each with a descriptor of its own, and the
// features it sees them as, a third of a pixel off.
Scatter scatter_before(const TrueCamera& camera, int count, int seed) {
  cv::RNG rng(static_cast<std::uint64_t>(seed));
  const Axes axes = axes_of(camera);
  Scatter scatter{
      {cv::Mat(count, 3, CV_64F), cv::Mat(count, kDescriptor, CV_32F)}, {}};
  for (int i = 0; i < count; i++) {
    const cv::Point2d pixel(rng.uniform(10.0, kWidth - 10.0),
                            rng.uniform(10.0, kHeight - 10.0));
    const double depth = rng.uniform(4.0, 20.0);
    const cv::Vec3d point =
        camera.place + depth * axes.ahead +
        (pixel.x - kWidth / 2.0) / kFocal * depth * axes.right +
        (pixel.y - kHeight / 2.0) / kFocal * depth * axes.down;
    for (int axis = 0; axis < 3; axis++) {
      scatter.map.points.at<double>(i, axis) = point[axis];
    }
    scatter.seen.points.emplace_back(pixel.x + rng.uniform(-0.3, 0.3),
                                     pixel.y + rng.uniform(-0.3, 0.3));
  }
  rng.fill(scatter.map.descriptors, cv::RNG::UNIFORM, 0, 255);
  scatter.seen.descriptors = scatter.map.descriptors.clone();
  return scatter;
}

bool same(const std::optional<CameraPlaceHit>& a,
          const std::optional<CameraPlaceHit>& b) {
  if (!a || !b) {
    return !a && !b;
  }
  return a->x == b->x && a->y == b->y && a->z == b->z && a->yaw == b->yaw &&
         a->tilt == b->tilt && a->inliers == b->inliers &&
         a->matched == b->matched && a->rival == b->rival &&
         a->roll == b->roll && a->sd == b->sd;
}

void check_near(const std::optional<CameraPlaceHit>& hit,
                const TrueCamera& truth, double place, double degrees) {
  CHECK(hit.has_value());
  if (hit) {
    CHECK(cv::norm(cv::Vec3d(hit->x, hit->y, hit->z) - truth.place) < place);
    CHECK(std::abs(hit->yaw - truth.yaw) < degrees);
    CHECK(std::abs(hit->tilt - truth.tilt) < degrees);
  }
}

// The place and the turn are in the map's axes however far the camera turned.
void check_turned_cameras() {
  constexpr int kPoints = 400;
  for (const double yaw : {0.0, 35.0, -60.0, 120.0, -170.0}) {
    const TrueCamera truth{yaw, 12, {1.5, -0.6, 2.5}};
    const Scatter scatter = scatter_before(truth, kPoints, 7);
    const CameraPlaceReader reader(make_spec(), Box{0, 0, 1, 1}, 16.0 / 9.0,
                                   {scatter.map});
    const auto hit = reader.find_camera(scatter.map, scatter.seen);
    check_near(hit, truth, 0.02, 0.05);
    if (hit) {
      CHECK(hit->inliers == kPoints && hit->matched > kPoints * 9 / 10);
      CHECK(hit->rival == 0 && std::abs(hit->roll) < 0.1);
      CHECK(hit->sd[0] > 0 && hit->sd[0] < 0.01);
    }
    CHECK(same(hit, reader.find_camera(scatter.map, scatter.seen)));
  }
}

// Half the points seen from here and half from elsewhere, as when a place has
// a look-alike: the other camera's share is the rival.
void check_rival_and_strangers() {
  const TrueCamera here{35, 5, {0, 0, 0}};
  const TrueCamera there{20, 5, {2, 0, 1}};
  Scatter scatter = scatter_before(here, 200, 1);
  const Scatter other = scatter_before(there, 100, 2);
  scatter.map.points.push_back(other.map.points);
  scatter.map.descriptors.push_back(other.map.descriptors);
  scatter.seen.descriptors.push_back(other.seen.descriptors);
  scatter.seen.points.insert(scatter.seen.points.end(),
                             other.seen.points.begin(),
                             other.seen.points.end());
  const CameraPlaceReader reader(make_spec(), Box{0, 0, 1, 1}, 16.0 / 9.0,
                                 {scatter.map});
  const auto hit = reader.find_camera(scatter.map, scatter.seen);
  check_near(hit, here, 0.05, 0.1);
  CHECK(hit && hit->rival > 90 && hit->rival <= 100);

  const Scatter stranger = scatter_before(here, 300, 3);
  CHECK(!reader.find_camera(scatter.map, stranger.seen).has_value());
  CHECK(!reader.find_camera(scatter.map, PictureFeatures{}).has_value());
}

cv::Mat draw_wall(int seed) {
  cv::Mat wall(kHeight, kWidth, CV_8UC3);
  cv::RNG rng(static_cast<std::uint64_t>(seed));
  rng.fill(wall, cv::RNG::UNIFORM, 20, 235);
  cv::GaussianBlur(wall, wall, cv::Size(9, 9), 2.0);
  return wall;
}

// The picture `camera` takes of the wall that `wall` shows from the map's
// origin, kWallAhead ahead of it.
cv::Mat picture_from(const TrueCamera& camera, const cv::Mat& wall) {
  const Axes axes = axes_of(camera);
  std::vector<cv::Point2f> on_wall;
  std::vector<cv::Point2f> in_picture;
  for (const cv::Point2f corner :
       {cv::Point2f(0, 0), cv::Point2f(kWidth, 0), cv::Point2f(0, kHeight),
        cv::Point2f(kWidth, kHeight)}) {
    const cv::Vec3d point((corner.x - kWidth / 2.0) / kFocal * kWallAhead,
                          (corner.y - kHeight / 2.0) / kFocal * kWallAhead,
                          kWallAhead);
    const cv::Vec3d off = point - camera.place;
    const double depth = off.dot(axes.ahead);
    on_wall.push_back(corner);
    in_picture.emplace_back(
        static_cast<float>(kFocal * off.dot(axes.right) / depth +
                           kWidth / 2.0),
        static_cast<float>(kFocal * off.dot(axes.down) / depth +
                           kHeight / 2.0));
  }
  cv::Mat picture;
  cv::warpPerspective(wall, picture,
                      cv::getPerspectiveTransform(on_wall, in_picture),
                      wall.size());
  return picture;
}

void append_float(std::string& bytes, float value) {
  std::uint32_t bits = 0;
  static_assert(sizeof bits == sizeof value);
  std::memcpy(&bits, &value, sizeof bits);
  for (int shift = 0; shift < 32; shift += 8) {
    bytes.push_back(static_cast<char>((bits >> shift) & 0xffU));
  }
}

// Uploads the wall's own features as a map and returns its hash.
std::string upload_wall(PointMapStore& maps, const cv::Mat& wall) {
  const CameraPlaceReader reader(make_spec(), Box{0, 0, 1, 1}, 16.0 / 9.0, {});
  const PictureFeatures seen = reader.features(wall);
  std::string points;
  for (const cv::Point2d& at : seen.points) {
    append_float(points, static_cast<float>((at.x - kWidth / 2.0) / kFocal *
                                            kWallAhead));
    append_float(points, static_cast<float>((at.y - kHeight / 2.0) / kFocal *
                                            kWallAhead));
    append_float(points, static_cast<float>(kWallAhead));
  }
  cv::Mat bytes;
  seen.descriptors.convertTo(bytes, CV_8U);
  return maps
      .add(points, {reinterpret_cast<const char*>(bytes.data), bytes.total()})
      .value_or("");
}

const TrueCamera kVisitor{-12, 4, {1.2, 0.3, 1.5}};

ProbeSpec place_probe(std::vector<std::string> maps) {
  ProbeSpec probe{.id = "place",
                  .kind = std::string(kCameraPlaceKind),
                  .box = Box{0, 0, 1, 1},
                  .delivery = "latest"};
  probe.camera_place = make_spec();
  probe.camera_place.maps = std::move(maps);
  return probe;
}

std::vector<std::optional<CameraPlaceHit>> hits_of(
    const std::optional<ProbeResult>& result) {
  const auto* place = result ? std::get_if<CameraPlace>(&*result) : nullptr;
  CHECK(place != nullptr);
  return place != nullptr ? place->hits
                          : std::vector<std::optional<CameraPlaceHit>>();
}

// One picture against its wall and another, whole and as the middle of a frame
// twice its size.
void check_pictures(const PointMapStore& maps, const ProbeSpec& spec,
                    const cv::Mat& picture) {
  FrameProbe probe =
      map_probe(spec, TemplateStore{}, Viewport{}, kWidth, kHeight, maps);
  const auto hits = hits_of(evaluate_probe(probe, picture, 0));
  CHECK(hits.size() == 2);
  if (hits.size() == 2) {
    check_near(hits[0], kVisitor, 0.05, 0.3);
    CHECK(!hits[1] || hits[1]->inliers < 20);
  }

  cv::Mat frame(kHeight * 4, kWidth * 4, CV_8UC3, cv::Scalar(0, 0, 0));
  cv::resize(picture, frame(cv::Rect(kWidth, kHeight, kWidth * 2, kHeight * 2)),
             cv::Size(kWidth * 2, kHeight * 2));
  Viewport middle;
  middle.picture = Box{0.25, 0.25, 0.5, 0.5};
  FrameProbe inset = map_probe(spec, TemplateStore{}, middle, frame.cols,
                               frame.rows, maps);
  const auto inset_hits = hits_of(evaluate_probe(inset, frame, 0));
  CHECK(inset_hits.size() == 2);
  if (!inset_hits.empty()) {
    check_near(inset_hits[0], kVisitor, 0.05, 0.3);
  }
}

// The answer is the same again, also while other threads run OpenCV on
// pictures of their own and draw from its random numbers.
void check_repeats_beside_other_work(const PointMapStore& maps,
                                     const ProbeSpec& spec,
                                     const cv::Mat& picture) {
  FrameProbe probe =
      map_probe(spec, TemplateStore{}, Viewport{}, kWidth, kHeight, maps);
  const auto alone = hits_of(evaluate_probe(probe, picture, 0));
  std::atomic<bool> stop{false};
  std::vector<std::thread> others;
  for (int seed = 10; seed < 13; seed++) {
    others.emplace_back([&stop, seed] {
      const cv::Mat wall = draw_wall(seed);
      const CameraPlaceReader reader(make_spec(), Box{0, 0, 1, 1}, 16.0 / 9.0,
                                     {});
      while (!stop.load()) {
        cv::theRNG().uniform(0, 100);
        reader.features(wall);
      }
    });
  }
  constexpr int kRepeats = 4;
  for (int i = 0; i < kRepeats; i++) {
    cv::theRNG().uniform(0, 100);
    const auto again = hits_of(evaluate_probe(probe, picture, 0));
    CHECK(again.size() == alone.size() && !again.empty());
    for (std::size_t k = 0; k < again.size() && k < alone.size(); k++) {
      CHECK(same(again[k], alone[k]));
    }
  }
  stop.store(true);
  for (std::thread& other : others) {
    other.join();
  }
}

// The next result the frame loop gets, showing it `picture` as frames from
// `seq` on, 10 ms apart; `seq` is then past the frame that brought it.
std::optional<CameraPlace> next_place(FrameProbe& probe, const cv::Mat& picture,
                                      CameraPlaceWorker& worker,
                                      std::int64_t& seq) {
  constexpr int kFrames = 6000;
  constexpr int kFrameMs = 10;
  for (int i = 0; i < kFrames; i++) {
    const auto result = exchange_camera_place(
        probe, picture, seq, static_cast<double>(seq * kFrameMs), worker);
    seq++;
    if (result) {
      return std::get<CameraPlace>(*result);
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(kFrameMs));
  }
  return std::nullopt;
}

void check_worker(const PointMapStore& maps, ProbeSpec spec,
                  const cv::Mat& picture) {
  CameraPlaceWorker worker;
  spec.camera_place.min_dt_ms = 50;
  FrameProbe probe =
      map_probe(spec, TemplateStore{}, Viewport{}, kWidth, kHeight, maps);
  FrameProbe twin =
      map_probe(spec, TemplateStore{}, Viewport{}, kWidth, kHeight, maps);
  const auto at_once = hits_of(evaluate_probe(twin, picture, 0));
  reset_probe_state(twin);

  // The picture is copied: the frame changes under the read, as a backend's
  // does.
  cv::Mat frame = picture.clone();
  CHECK(!exchange_camera_place(probe, frame, 1, 10, worker).has_value());
  frame.setTo(cv::Scalar(0, 0, 0));
  std::int64_t seq = 2;
  const std::optional<CameraPlace> first =
      next_place(probe, frame, worker, seq);
  CHECK(first && first->seq == 1 && first->t_ms == 10);
  CHECK(first && first->hits.size() == 2 && !at_once.empty() &&
        same(first->hits[0], at_once[0]));
  // The black picture read next was at least min_dt_ms after the first.
  const std::optional<CameraPlace> second =
      next_place(probe, frame, worker, seq);
  CHECK(second && second->seq >= 6 && !second->hits[0] && !second->hits[1]);

  // A reset forgets the picture with the worker; two probes share the worker.
  reset_probe_state(probe);
  CHECK(!exchange_camera_place(probe, picture, 100, 1000, worker));
  reset_probe_state(probe);
  seq = 200;
  std::int64_t twin_seq = 300;
  CHECK(!exchange_camera_place(twin, picture, 299, 2990, worker));
  const std::optional<CameraPlace> after =
      next_place(probe, picture, worker, seq);
  const std::optional<CameraPlace> beside =
      next_place(twin, picture, worker, twin_seq);
  CHECK(after && after->seq == 200);
  CHECK(beside && beside->seq == 299);
}

// How long to wait for what must come: only a failing test waits it out.
constexpr std::chrono::seconds kPatience{20};

template <typename Holds>
bool comes_true(Holds holds) {
  const auto end = std::chrono::steady_clock::now() + kPatience;
  while (!holds()) {
    if (std::chrono::steady_clock::now() > end) {
      return false;
    }
    std::this_thread::sleep_for(std::chrono::milliseconds(1));
  }
  return true;
}

// A worker that goes ends the read under way and leaves no one waiting for the
// picture queued behind it.
void check_worker_goes_mid_read(const cv::Mat& picture) {
  const auto reader = std::make_shared<const CameraPlaceReader>(
      make_spec(), Box{0, 0, 1, 1}, 16.0 / 9.0, std::vector<PointMap>());
  auto worker = std::make_unique<CameraPlaceWorker>();
  const auto under_way = worker->read(reader, picture, 1, 10);
  const auto queued = worker->read(reader, picture, 2, 20);
  CHECK(comes_true([&] { return reader.use_count() > 1; }));  // it reads
  worker.reset();
  const std::chrono::seconds at_once(0);
  CHECK(under_way.wait_for(at_once) == std::future_status::ready);
  CHECK(queued.wait_for(at_once) == std::future_status::ready);
}

// Shows one picture 60 times a second.
class StillScreen : public FrameSource {
 public:
  explicit StillScreen(cv::Mat picture) : picture_(std::move(picture)) {}

  bool read(cv::Mat& frame) override {
    std::this_thread::sleep_for(std::chrono::milliseconds(16));
    frame = picture_.clone();
    return true;
  }
  double frame_rate() const override { return 60; }

 private:
  cv::Mat picture_;
};

// Whether a line with `text` comes from the server; the line is then `found`.
bool line_comes(Socket& socket, LineBuffer& lines, const char* text,
                std::string& found) {
  const auto end = std::chrono::steady_clock::now() + kPatience;
  while (std::chrono::steady_clock::now() < end) {
    while (auto line = lines.next_line()) {
      if (line->find(text) != std::string::npos) {
        found = *line;
        return true;
      }
    }
    if (poll_readable({&socket}, 10)[0]) {
      const auto data = socket.receive_some();
      if (!data) {
        return false;
      }
      lines.append(*data);
    }
  }
  return false;
}

// The golden upload of a map, on one line.
std::string upload_line() {
  std::ifstream file(std::string(GAMEPILOT_CONTRACTS_DIR) +
                     "/80-upload_point_map.request.json");
  std::string text{std::istreambuf_iterator<char>(file), {}};
  std::erase(text, '\n');
  std::erase(text, '\r');
  return text + "\n";
}

// A server stopped while A is held and a picture is being read lets go of A
// before it waits for the read: when run() returns, with the server and its
// worker still there.
void check_stop_mid_read(const cv::Mat& wall) {
  cv::Mat screen;
  cv::resize(wall, screen, cv::Size(1920, 1080));
  const Clock clock;
  test::FakeConsole console(clock);
  SwitchBackend backend(std::make_unique<StillScreen>(screen), console.session,
                        clock, SwitchOptions{});
  ServerOptions options;
  options.port = 0;
  auto server = std::make_unique<Server>(backend, options, clock);
  std::atomic<bool> stop{false};
  std::thread serving([&] { server->run(stop); });

  Socket client = connect_local(server->port());
  LineBuffer lines;
  std::string line;
  CHECK(client.send_all(upload_line()));
  CHECK(line_comes(client, lines, R"("map")", line));
  const std::string map = parse_message(line)
                              .to_object_throw()
                              .get_object_throw("result")
                              .get_string_throw("map");
  CHECK(client.send_all(
      R"({"jsonrpc":"2.0","id":2,"method":"submit","params":{"batch_id":"hold","commands":[{"press":["A"],"hold_ms":60000,"cooldown_ms":0}]}})"
      "\n"));
  CHECK(comes_true([&] { return console.board.pressed_at(clock.now_ms()); }));
  CHECK(client.send_all(
      R"({"jsonrpc":"2.0","id":3,"method":"subscribe","params":{"probes":[{"id":"place","kind":"core.camera_place@1","box":{"x":0,"y":0,"w":1,"h":1},"delivery":"latest","focal":0.65,"work_width":1920,"maps":[")" +
      map + "\"]}]}}\n"));
  // The frame that brings a place also hands the worker the next picture.
  CHECK(line_comes(client, lines, R"("hits")", line));

  stop.store(true);
  serving.join();
  CHECK(comes_true([&] { return !console.board.pressed_at(clock.now_ms()); }));
  server.reset();
}

}  // namespace

int main() {
  init_sockets();
  check_turned_cameras();
  check_rival_and_strangers();

  PointMapStore maps;
  const cv::Mat wall = draw_wall(21);
  const std::string here = upload_wall(maps, wall);
  const std::string elsewhere = upload_wall(maps, draw_wall(22));
  const ProbeSpec spec = place_probe({here, elsewhere});
  const cv::Mat picture = picture_from(kVisitor, wall);
  check_pictures(maps, spec, picture);
  check_repeats_beside_other_work(maps, spec, picture);
  check_worker(maps, spec, picture);
  check_worker_goes_mid_read(picture);
  check_stop_mid_read(wall);

  bool refused = false;
  try {
    map_probe(place_probe({"no-such-map"}), TemplateStore{}, Viewport{}, kWidth,
              kHeight, maps);
  } catch (const RpcError& error) {
    refused = error.code() == kInvalidParams;
  }
  CHECK(refused);
  return TEST_RESULT();
}
