// contact_sheet: lays images out in one grid, each scaled to a 320x180 tile
// with its label in a strip at the tile's top, and writes the grid as one
// JPEG. `gamepilot runs frames` picks a run's recorded frames and labels them;
// this tool only draws.
//
//   contact_sheet --out FILE [--cols N] IMAGE LABEL [IMAGE LABEL ...]

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <opencv2/imgcodecs.hpp>
#include <opencv2/imgproc.hpp>
#include <string>
#include <string_view>
#include <vector>

#include "Common/Cpp/Filesystem/FileIO.h"

namespace pa = PokemonAutomation;

namespace {

constexpr int kDefaultCols = 4;
constexpr int kDefaultTileWidth = 320;
constexpr int kDefaultTileHeight = 180;
constexpr int kStripHeight = 18;
constexpr double kFontScale = 0.45;
constexpr int kTextX = 4;
constexpr int kTextBaseline = 13;
constexpr int kJpegQuality = 85;
constexpr long kMaxValue = 4096;

int usage() {
  std::fputs(
      "usage: contact_sheet --out FILE [--cols N] "
      "IMAGE LABEL [IMAGE LABEL ...]\n",
      stderr);
  return 2;
}

struct Tile {
  std::string image;
  std::string label;
};

struct Options {
  std::string out;
  int cols = kDefaultCols;
  cv::Size tile{kDefaultTileWidth, kDefaultTileHeight};
  std::vector<Tile> tiles;
};

bool parse_positive(const char* text, int& value) {
  char* end = nullptr;
  const long parsed = std::strtol(text, &end, 10);
  if (end == text || *end != '\0' || parsed <= 0 || parsed > kMaxValue) {
    return false;
  }
  value = static_cast<int>(parsed);
  return true;
}

bool parse(int argc, char** argv, Options& options) {
  std::vector<std::string> rest;
  for (int i = 1; i < argc; i++) {
    const std::string_view arg = argv[i];
    const bool has_value = i + 1 < argc;
    if (arg == "--out" && has_value) {
      options.out = argv[++i];
    } else if (arg == "--cols" && has_value) {
      if (!parse_positive(argv[++i], options.cols)) {
        return false;
      }
    } else {
      rest.emplace_back(arg);
    }
  }
  if (options.out.empty() || rest.empty() || rest.size() % 2 != 0) {
    return false;
  }
  for (std::size_t i = 0; i < rest.size(); i += 2) {
    options.tiles.push_back({rest[i], rest[i + 1]});
  }
  return true;
}

// The image scaled to the tile, or a black tile when it cannot be read.
cv::Mat tile_image(const Tile& tile, cv::Size size) {
  std::string bytes;
  cv::Mat image;
  if (pa::file_to_string(tile.image, bytes)) {
    const std::vector<unsigned char> data(bytes.begin(), bytes.end());
    image = cv::imdecode(data, cv::IMREAD_COLOR);
  }
  cv::Mat scaled(size, CV_8UC3, cv::Scalar(0, 0, 0));
  if (image.empty()) {
    std::fprintf(stderr, "contact_sheet: %s: not an image\n",
                 tile.image.c_str());
  } else {
    cv::resize(image, scaled, size, 0, 0, cv::INTER_AREA);
  }
  cv::rectangle(scaled, cv::Rect(0, 0, size.width, kStripHeight),
                cv::Scalar(0, 0, 0), cv::FILLED);
  cv::putText(scaled, tile.label, cv::Point(kTextX, kTextBaseline),
              cv::FONT_HERSHEY_SIMPLEX, kFontScale, cv::Scalar(255, 255, 255),
              1, cv::LINE_AA);
  return scaled;
}

cv::Mat sheet(const Options& options) {
  const int count = static_cast<int>(options.tiles.size());
  const int cols = std::min(options.cols, count);
  const int rows = (count + cols - 1) / cols;
  cv::Mat grid(rows * options.tile.height, cols * options.tile.width, CV_8UC3,
               cv::Scalar(32, 32, 32));
  for (int i = 0; i < count; i++) {
    const cv::Rect cell((i % cols) * options.tile.width,
                        (i / cols) * options.tile.height, options.tile.width,
                        options.tile.height);
    tile_image(options.tiles[static_cast<std::size_t>(i)], options.tile)
        .copyTo(grid(cell));
  }
  return grid;
}

}  // namespace

int main(int argc, char** argv) {
  Options options;
  if (!parse(argc, argv, options)) {
    return usage();
  }
  std::vector<unsigned char> bytes;
  if (!cv::imencode(".jpg", sheet(options), bytes,
                    {cv::IMWRITE_JPEG_QUALITY, kJpegQuality})) {
    std::fputs("contact_sheet: cannot encode the sheet\n", stderr);
    return 1;
  }
  pa::FileIO file;
  if (!file.open(options.out, pa::FileMode::WRITE | pa::FileMode::BINARY) ||
      file.write(bytes.data(), bytes.size()) != bytes.size()) {
    std::fprintf(stderr, "contact_sheet: cannot write %s\n",
                 options.out.c_str());
    return 1;
  }
  return 0;
}
