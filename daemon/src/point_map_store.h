// Maps of 3D points the client uploaded, keyed by the SHA-256 of their bytes.
// They live until the client disconnects.

#pragma once

#include <map>
#include <opencv2/core.hpp>
#include <optional>
#include <string>
#include <string_view>

namespace gamepilot {

struct PointMap {
  cv::Mat points;       // n x 3 CV_64F: x, y, z in the map's axes and units
  cv::Mat descriptors;  // n x 128 CV_32F: each point's SIFT descriptor
};

class PointMapStore {
 public:
  // Keeps a map of n x 3 little-endian float32 and n x 128 bytes. Returns its
  // hash (lowercase hex SHA-256 of the points then the descriptors), or
  // nullopt with no point, another length or a coordinate that is not finite.
  // Adding the same bytes again keeps one copy and returns the same hash.
  std::optional<std::string> add(std::string_view points,
                                 std::string_view descriptors);

  // The map with this hash, or nullptr.
  const PointMap* find(const std::string& hash) const;

 private:
  std::map<std::string, PointMap> maps_;
};

}  // namespace gamepilot
