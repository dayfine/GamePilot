#include "camera_place.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <exception>
#include <iterator>
#include <limits>
#include <numbers>
#include <numeric>
#include <opencv2/calib3d.hpp>
#include <utility>

#include "work_picture.h"

namespace gamepilot {

namespace {

constexpr int kFree = 5;  // yaw, tilt, x, y, z
constexpr double kDegrees = 180.0 / std::numbers::pi;
// Points nearer than this to the camera (map units) are not looked for.
constexpr double kMinDepth = 0.15;
constexpr std::size_t kMinMatches = 8;

using Vec5 = cv::Vec<double, kFree>;
using Mat5 = cv::Matx<double, kFree, kFree>;

// Yaw and tilt in radians, then the place.
struct Camera {
  Vec5 free;
  cv::Vec3d place() const { return {free[2], free[3], free[4]}; }
};

struct Match {
  int feature = 0;
  int point = 0;
};

// A camera's rotation (camera to map) and its derivatives by yaw and tilt.
struct Rotation {
  cv::Matx33d turn;
  cv::Matx33d by_yaw;
  cv::Matx33d by_tilt;

  explicit Rotation(const Camera& camera) {
    const double cy = std::cos(camera.free[0]);
    const double sy = std::sin(camera.free[0]);
    const double ct = std::cos(camera.free[1]);
    const double st = std::sin(camera.free[1]);
    const cv::Matx33d yaw(cy, 0, sy, 0, 1, 0, -sy, 0, cy);
    const cv::Matx33d tilt(1, 0, 0, 0, ct, st, 0, -st, ct);
    turn = yaw * tilt;
    by_yaw = cv::Matx33d(-sy, 0, cy, 0, 0, 0, -cy, 0, -sy) * tilt;
    by_tilt = yaw * cv::Matx33d(0, 0, 0, 0, -st, ct, 0, -ct, -st);
  }
};

struct Lens {
  double focal = 0;  // work pixels
  cv::Point2d centre;

  cv::Point2d show(const cv::Vec3d& seen, double depth) const {
    return {focal * seen[0] / depth + centre.x,
            focal * seen[1] / depth + centre.y};
  }
};

cv::Vec3d point_at(const PointMap& map, int row) {
  const double* p = map.points.ptr<double>(row);
  return {p[0], p[1], p[2]};
}

double squared(const cv::Point2d& d) { return d.x * d.x + d.y * d.y; }

// How far from its feature the camera shows a match's point; infinite for a
// point behind it.
double misfit(const PointMap& map, const PictureFeatures& seen,
              const Match& match, const Camera& camera, const Rotation& rot,
              const Lens& lens) {
  const cv::Vec3d p =
      rot.turn.t() * (point_at(map, match.point) - camera.place());
  if (p[2] <= kMinDepth) {
    return std::numeric_limits<double>::infinity();
  }
  const cv::Point2d& at = seen.points[static_cast<std::size_t>(match.feature)];
  return std::sqrt(squared(lens.show(p, p[2]) - at));
}

// Features whose descriptor is clearly nearer to one point than to any other.
std::vector<Match> first_matches(const PointMap& map,
                                 const PictureFeatures& seen, double ratio) {
  std::vector<std::vector<cv::DMatch>> pairs;
  cv::BFMatcher(cv::NORM_L2).knnMatch(seen.descriptors, map.descriptors, pairs,
                                      2);
  std::vector<Match> matches;
  for (const auto& pair : pairs) {
    if (pair.size() == 2 && pair[0].distance < ratio * pair[1].distance) {
      matches.push_back({pair[0].queryIdx, pair[0].trainIdx});
    }
  }
  return matches;
}

struct FirstCamera {
  Camera camera;
  double roll = 0;  // degrees
  int matched = 0;
};

// The camera most matches agree on. OpenCV seeds this RANSAC afresh in every
// call, so the same matches give the same camera.
std::optional<FirstCamera> camera_by_ransac(const PointMap& map,
                                            const PictureFeatures& seen,
                                            const std::vector<Match>& matches,
                                            const Lens& lens,
                                            double ransac_px) {
  constexpr int kRounds = 2000;
  constexpr double kConfidence = 0.999;
  if (matches.size() < kMinMatches) {
    return std::nullopt;
  }
  std::vector<cv::Point3d> points;
  std::vector<cv::Point2d> pixels;
  for (const Match& match : matches) {
    points.emplace_back(point_at(map, match.point));
    pixels.push_back(seen.points[static_cast<std::size_t>(match.feature)]);
  }
  const cv::Matx33d lens_matrix(lens.focal, 0, lens.centre.x, 0, lens.focal,
                                lens.centre.y, 0, 0, 1);
  cv::Vec3d turn;
  cv::Vec3d shift;
  std::vector<int> agree;
  if (!cv::solvePnPRansac(points, pixels, lens_matrix, cv::noArray(), turn,
                          shift, false, kRounds, static_cast<float>(ransac_px),
                          kConfidence, agree, cv::SOLVEPNP_AP3P) ||
      agree.size() < kMinMatches) {
    return std::nullopt;
  }
  std::vector<cv::Point3d> agreed_points;
  std::vector<cv::Point2d> agreed_pixels;
  for (const int i : agree) {
    agreed_points.push_back(points[static_cast<std::size_t>(i)]);
    agreed_pixels.push_back(pixels[static_cast<std::size_t>(i)]);
  }
  // The camera OpenCV returns can have every point behind it; SQPnP keeps them
  // in front.
  if (!cv::solvePnP(agreed_points, agreed_pixels, lens_matrix, cv::noArray(),
                    turn, shift, false, cv::SOLVEPNP_SQPNP)) {
    return std::nullopt;
  }
  cv::Matx33d to_camera;
  cv::Rodrigues(turn, to_camera);
  const cv::Matx33d to_map = to_camera.t();
  const cv::Vec3d place = -(to_map * shift);
  FirstCamera first;
  first.camera.free = Vec5(std::atan2(to_map(0, 2), to_map(2, 2)),
                           std::asin(std::clamp(to_map(1, 2), -1.0, 1.0)),
                           place[0], place[1], place[2]);
  first.roll = std::asin(std::clamp(to_map(1, 0), -1.0, 1.0)) * kDegrees;
  first.matched = static_cast<int>(agree.size());
  return first;
}

// One to one: for each point the camera shows in the picture, the most alike
// feature within `radius` of it; for a feature of several points, the most
// alike of them.
std::vector<Match> matches_near(const PointMap& map,
                                const PictureFeatures& seen,
                                const std::vector<int>& by_row,
                                const Camera& camera, const Lens& lens,
                                cv::Size picture, double radius,
                                double farthest) {
  const Rotation rot(camera);
  const auto row_of = [&seen](int feature) {
    return seen.points[static_cast<std::size_t>(feature)].y;
  };
  struct Best {
    double unlike = std::numeric_limits<double>::infinity();
    int point = -1;
  };
  std::vector<Best> best(seen.points.size());
  for (int point = 0; point < map.points.rows; point++) {
    const cv::Vec3d p = rot.turn.t() * (point_at(map, point) - camera.place());
    if (p[2] <= kMinDepth) {
      continue;
    }
    const cv::Point2d at = lens.show(p, p[2]);
    if (at.x <= 0 || at.y <= 0 || at.x >= picture.width ||
        at.y >= picture.height) {
      continue;
    }
    double nearest = std::numeric_limits<double>::infinity();
    int feature = -1;
    for (auto it = std::lower_bound(
             by_row.begin(), by_row.end(), at.y - radius,
             [&row_of](int f, double y) { return row_of(f) < y; });
         it != by_row.end() && row_of(*it) <= at.y + radius; ++it) {
      if (squared(seen.points[static_cast<std::size_t>(*it)] - at) >=
          radius * radius) {
        continue;
      }
      const double unlike =
          cv::norm(map.descriptors.row(point), seen.descriptors.row(*it),
                   cv::NORM_L2);
      if (unlike < nearest || (unlike == nearest && *it < feature)) {
        nearest = unlike;
        feature = *it;
      }
    }
    if (nearest >= farthest) {
      continue;
    }
    Best& kept = best[static_cast<std::size_t>(feature)];
    if (nearest < kept.unlike) {
      kept = Best{nearest, point};
    }
  }
  std::vector<Match> matches;
  for (std::size_t f = 0; f < best.size(); f++) {
    if (best[f].point >= 0) {
      matches.push_back({static_cast<int>(f), best[f].point});
    }
  }
  return matches;
}

// The matches' robust misfit at a camera, with its slope and curvature.
struct Misfit {
  double cost = 0;
  Mat5 info = Mat5::zeros();
  Vec5 slope;
  double scatter = 0;  // weighted sum of squared pixels
};

Misfit misfit_at(const PointMap& map, const PictureFeatures& seen,
                 const std::vector<Match>& matches, const Camera& camera,
                 const Lens& lens, double soft) {
  constexpr double kMinFitDepth = 0.05;
  const Rotation rot(camera);
  Misfit sum;
  for (const Match& match : matches) {
    const cv::Vec3d off = point_at(map, match.point) - camera.place();
    const cv::Vec3d p = rot.turn.t() * off;
    const double depth = std::max(p[2], kMinFitDepth);
    const cv::Point2d res =
        lens.show(p, depth) -
        seen.points[static_cast<std::size_t>(match.feature)];
    const cv::Matx23d by_seen(lens.focal / depth, 0,
                              -lens.focal * p[0] / (depth * depth), 0,
                              lens.focal / depth,
                              -lens.focal * p[1] / (depth * depth));
    const cv::Vec2d by_yaw = by_seen * (rot.by_yaw.t() * off);
    const cv::Vec2d by_tilt = by_seen * (rot.by_tilt.t() * off);
    const cv::Matx23d by_place = -(by_seen * rot.turn.t());
    cv::Matx<double, 2, kFree> by_free;
    for (int i = 0; i < 2; i++) {
      by_free(i, 0) = by_yaw[i];
      by_free(i, 1) = by_tilt[i];
      for (int axis = 0; axis < 3; axis++) {
        by_free(i, 2 + axis) = by_place(i, axis);
      }
    }
    const double square = squared(res);
    const double weight = 1 / (1 + square / (soft * soft));
    sum.cost += std::log1p(square / (soft * soft));
    sum.info += weight * (by_free.t() * by_free);
    sum.slope += weight * (by_free.t() * cv::Vec2d(res.x, res.y));
    sum.scatter += weight * square;
  }
  return sum;
}

struct Fit {
  Camera camera;
  Mat5 spread;  // covariance from the matches' scatter
};

// The camera without roll nearest `camera` that fits the matches
// (Levenberg-Marquardt); a misfit of `soft` halves a match's weight.
Fit fit_camera(const PointMap& map, const PictureFeatures& seen,
               const std::vector<Match>& matches, Camera camera,
               const Lens& lens, double soft) {
  constexpr int kRounds = 50;
  constexpr double kFirstDamping = 1e-3;
  constexpr double kLeastDamping = 1e-9;
  constexpr double kMostDamping = 1e6;
  constexpr double kDampingStep = 10;
  constexpr double kEnoughGain = 1e-4;
  const Mat5 floor = 1e-9 * Mat5::eye();
  Misfit now = misfit_at(map, seen, matches, camera, lens, soft);
  double damping = kFirstDamping;
  for (int round = 0; round < kRounds; round++) {
    const Mat5 damped =
        now.info + damping * Mat5::diag(now.info.diag()) + floor;
    const Vec5 step = damped.solve(now.slope, cv::DECOMP_LU);
    const Camera moved{camera.free - step};
    const Misfit next = misfit_at(map, seen, matches, moved, lens, soft);
    if (next.cost < now.cost) {
      const bool done = now.cost - next.cost < kEnoughGain;
      camera = moved;
      now = next;
      damping = std::max(damping / kDampingStep, kLeastDamping);
      if (done) {
        break;
      }
    } else {
      damping *= kDampingStep;
      if (damping > kMostDamping) {
        break;
      }
    }
  }
  const double free_pixels =
      std::max(1.0, 2.0 * static_cast<double>(matches.size()) - kFree);
  return Fit{camera, (now.info + floor).inv(cv::DECOMP_LU) *
                         (now.scatter / free_pixels)};
}

}  // namespace

CameraPlaceReader::CameraPlaceReader(CameraPlaceSpec spec, const Box& box,
                                     double picture_aspect,
                                     std::vector<PointMap> maps)
    : spec_(std::move(spec)),
      work_size_(work_size_of(spec_.work_width, picture_aspect)),
      mask_(feature_mask(box, spec_.exclude, work_size_)),
      maps_(std::move(maps)) {
  constexpr int kOctaveLayers = 3;
  constexpr double kSigma = 1.6;
  constexpr int kTiles = 8;
  sift_ = cv::SIFT::create(spec_.features, kOctaveLayers, spec_.contrast,
                           spec_.edge, kSigma);
  clahe_ = cv::createCLAHE(spec_.clahe, cv::Size(kTiles, kTiles));
}

PictureFeatures CameraPlaceReader::features(const cv::Mat& picture) const {
  cv::Mat even;
  clahe_->apply(gray_work_picture(picture, work_size_), even);
  std::vector<cv::KeyPoint> found;
  PictureFeatures seen;
  sift_->detectAndCompute(even, mask_, found, seen.descriptors);
  for (const cv::KeyPoint& point : found) {
    seen.points.emplace_back(point.pt);
  }
  return seen;
}

std::optional<CameraPlaceHit> CameraPlaceReader::find_camera(
    const PointMap& map, const PictureFeatures& seen) const {
  constexpr int kNeighbours = 2;
  constexpr double kSoftShare = 0.4;
  if (map.points.rows < kNeighbours || seen.points.size() < kMinMatches) {
    return std::nullopt;
  }
  const Lens lens{spec_.focal * work_size_.width,
                  cv::Point2d(work_size_.width / 2.0, work_size_.height / 2.0)};
  const std::vector<Match> first = first_matches(map, seen, spec_.ratio);
  const std::optional<FirstCamera> start =
      camera_by_ransac(map, seen, first, lens, spec_.ransac_px);
  if (!start) {
    return std::nullopt;
  }
  std::vector<int> by_row(seen.points.size());
  std::iota(by_row.begin(), by_row.end(), 0);
  std::stable_sort(by_row.begin(), by_row.end(), [&seen](int a, int b) {
    return seen.points[static_cast<std::size_t>(a)].y <
           seen.points[static_cast<std::size_t>(b)].y;
  });
  Fit fit{start->camera, Mat5::zeros()};
  std::vector<Match> matches;
  for (const double radius : spec_.guide_px) {
    matches = matches_near(map, seen, by_row, fit.camera, lens, work_size_,
                           radius, spec_.guide_distance);
    if (matches.size() < kMinMatches) {
      return std::nullopt;
    }
    fit = fit_camera(map, seen, matches, fit.camera, lens, kSoftShare * radius);
  }
  const Rotation rot(fit.camera);
  const auto off = [&](const Match& match) {
    return misfit(map, seen, match, fit.camera, rot, lens);
  };
  CameraPlaceHit hit;
  hit.yaw = fit.camera.free[0] * kDegrees;
  hit.tilt = fit.camera.free[1] * kDegrees;
  hit.x = fit.camera.free[2];
  hit.y = fit.camera.free[3];
  hit.z = fit.camera.free[4];
  hit.inliers = static_cast<int>(
      std::count_if(matches.begin(), matches.end(), [&](const Match& match) {
        return off(match) < spec_.inlier_px;
      }));
  hit.matched = start->matched;
  hit.roll = start->roll;
  std::vector<Match> rest;
  std::copy_if(first.begin(), first.end(), std::back_inserter(rest),
               [&](const Match& match) {
                 return off(match) > spec_.guide_px.front();
               });
  if (const std::optional<FirstCamera> other =
          camera_by_ransac(map, seen, rest, lens, spec_.ransac_px)) {
    hit.rival = other->matched;
  }
  const auto sd = [&fit](int i) { return std::sqrt(fit.spread(i, i)); };
  hit.sd = {sd(2), sd(3), sd(4), sd(0) * kDegrees, sd(1) * kDegrees};
  const bool finite =
      std::isfinite(hit.x + hit.y + hit.z + hit.yaw + hit.tilt) &&
      std::all_of(hit.sd.begin(), hit.sd.end(),
                  [](double value) { return std::isfinite(value); });
  return finite ? std::optional(hit) : std::nullopt;
}

std::vector<std::optional<CameraPlaceHit>> CameraPlaceReader::read(
    const cv::Mat& picture) const {
  std::vector<std::optional<CameraPlaceHit>> hits;
  try {
    const PictureFeatures seen = features(picture);
    for (const PointMap& map : maps_) {
      hits.push_back(find_camera(map, seen));
    }
  } catch (const std::exception& error) {
    std::fprintf(stderr, "daemon: a camera place was not read: %s\n",
                 error.what());
  }
  hits.resize(maps_.size());
  return hits;
}

}  // namespace gamepilot
