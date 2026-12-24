#include "point_map_store.h"

#include <bit>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <utility>

#include "Common/Cpp/Cryptography/SHA256.h"

namespace gamepilot {

namespace {

constexpr int kAxes = 3;
constexpr int kDescriptorBytes = 128;
constexpr std::size_t kFloatBytes = 4;
constexpr std::size_t kPointBytes = kAxes * kFloatBytes;

float little_endian_float(std::string_view bytes) {
  std::uint32_t bits = 0;
  for (std::size_t i = 0; i < kFloatBytes; i++) {
    bits |= static_cast<std::uint32_t>(static_cast<unsigned char>(bytes[i]))
            << (8 * i);
  }
  return std::bit_cast<float>(bits);
}

}  // namespace

std::optional<std::string> PointMapStore::add(std::string_view points,
                                              std::string_view descriptors) {
  const std::size_t count = points.size() / kPointBytes;
  if (count == 0 || points.size() != count * kPointBytes ||
      descriptors.size() != count * kDescriptorBytes) {
    return std::nullopt;
  }
  PokemonAutomation::SHA256 sha;
  sha.push(points.data(), points.size());
  sha.push(descriptors.data(), descriptors.size());
  sha.finish();
  std::string hash = sha.get_hash_hex();
  if (maps_.contains(hash)) {
    return hash;
  }
  const int rows = static_cast<int>(count);
  PointMap map{cv::Mat(rows, kAxes, CV_64F),
               cv::Mat(rows, kDescriptorBytes, CV_32F)};
  std::size_t at = 0;  // the next byte of the points
  for (int row = 0; row < rows; row++) {
    for (int axis = 0; axis < kAxes; axis++) {
      const float value =
          little_endian_float(points.substr(at, kFloatBytes));
      at += kFloatBytes;
      if (!std::isfinite(value)) {
        return std::nullopt;
      }
      map.points.at<double>(row, axis) = value;
    }
  }
  for (int row = 0; row < rows; row++) {
    for (int i = 0; i < kDescriptorBytes; i++) {
      map.descriptors.at<float>(row, i) = static_cast<unsigned char>(
          descriptors[static_cast<std::size_t>(row * kDescriptorBytes + i)]);
    }
  }
  maps_.emplace(hash, std::move(map));
  return hash;
}

const PointMap* PointMapStore::find(const std::string& hash) const {
  const auto it = maps_.find(hash);
  return it == maps_.end() ? nullptr : &it->second;
}

}  // namespace gamepilot
