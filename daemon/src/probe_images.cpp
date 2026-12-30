// probe_images: runs the daemon's probes on PNG images, offline (no backend,
// no socket), and prints one JSON line per image:
// {"image": path, "probes": {id: result}}, the `probes` object of a `frame`
// notification.
//
//   probe_images --spec probes.json [--viewport x,y,w,h|nso-gba|native]
//                [--game-size WxH] [--dt-ms MS] [--ocr-model DIR] image.png
//                [image.png ...]
//
// The spec file holds the `subscribe` params ({"probes": [...]}); a
// core.template_match@1 probe's `template`, a core.find@1 probe's
// `template` and `shape`, and a core.keyframe_match@1 probe's `references` are
// PNG paths, relative to the spec file's folder,
// that the tool uploads to its own template store.
// --viewport is where the game picture sits in every image, normalized
// (default the whole image, as on mGBA; a Switch capture has side bars, and
// nso-gba is the Switch's GBA app as the daemon's switch backend sees it;
// native is a full-screen Switch game, the whole image in 1920x1080 game
// pixels), and --game-size the picture's native size in game pixels (default
// 240x160, the GBA), which templates are given in. A viewport name sets the
// game size too, so a --game-size goes after it.

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <opencv2/imgcodecs.hpp>
#include <optional>
#include <string>
#include <string_view>
#include <utility>
#include <vector>

#include "Common/Cpp/Exceptions.h"
#include "Common/Cpp/Filesystem/FileIO.h"
#include "Common/Cpp/Filesystem/FilePath.h"
#include "Common/Cpp/Json/JsonValue.h"
#include "probe_evaluation.h"
#include "rpc.h"
#include "template_store.h"

namespace {

namespace gp = gamepilot;
namespace pa = PokemonAutomation;

int usage() {
  std::fputs(
      "usage: probe_images --spec FILE [--viewport x,y,w,h|nso-gba|native] "
      "[--game-size WxH] [--dt-ms MS] [--ocr-model DIR] IMAGE.png [IMAGE.png "
      "...]\n",
      stderr);
  return 2;
}

bool parse_dt_ms(const char* text, double& dt_ms) {
  char* end = nullptr;
  const double value = std::strtod(text, &end);
  if (end == text || *end != '\0' || !std::isfinite(value) || value < 0.0) {
    return false;
  }
  dt_ms = value;
  return true;
}

// "WxH" with both positive, into the viewport's game size.
bool parse_game_size(const char* text, gp::Viewport& viewport) {
  char* end = nullptr;
  const long width = std::strtol(text, &end, 10);
  if (end == text || *end != 'x') {
    return false;
  }
  const char* height_text = end + 1;
  const long height = std::strtol(height_text, &end, 10);
  if (end == height_text || *end != '\0' || width <= 0 || height <= 0) {
    return false;
  }
  viewport.game_width = static_cast<int>(width);
  viewport.game_height = static_cast<int>(height);
  return true;
}

// Thrown for a bad spec or image; main prints it and exits 1.
struct InputError {
  std::string message;
};

// The probes of the spec file, with each template PNG uploaded to `templates`
// and its path replaced by the hash.
std::vector<gp::ProbeSpec> load_probes(const std::string& spec_path,
                                       gp::TemplateStore& templates) {
  const pa::JsonValue spec = pa::load_json_file(spec_path);
  const pa::JsonObject* params = spec.to_object();
  if (params == nullptr) {
    throw InputError{spec_path + ": not a JSON object"};
  }
  std::vector<gp::ProbeSpec> probes = gp::decode_subscribe(*params).probes;
  const pa::Filesystem::Path folder =
      pa::Filesystem::Path(spec_path).parent_path();
  // Uploads the PNG at `path` (relative to the spec's folder) and puts its
  // hash in its place; an empty path stays empty.
  const auto upload = [&](std::string& path) {
    if (path.empty()) {
      return;
    }
    const std::string png_path = (folder / pa::Filesystem::Path(path)).string();
    const std::optional<std::string> hash =
        templates.add_png(pa::file_to_string(png_path));
    if (!hash) {
      throw InputError{png_path + ": not a PNG"};
    }
    path = *hash;
  };
  for (gp::ProbeSpec& probe : probes) {
    if (probe.kind == gp::kTemplateMatchKind ||
        probe.kind == gp::kTemplateNccKind) {
      upload(probe.template_hash);
    } else if (probe.find) {
      upload(probe.find->template_hash);
      upload(probe.find->shape_hash);
    } else if (probe.kind == gp::kKeyframeMatchKind) {
      for (std::string& reference : probe.keyframe.references) {
        upload(reference);
      }
    }
  }
  return probes;
}

cv::Mat load_image(const std::string& path) {
  const std::string bytes = pa::file_to_string(path);
  const std::vector<unsigned char> data(bytes.begin(), bytes.end());
  cv::Mat image = cv::imdecode(data, cv::IMREAD_COLOR);
  if (image.empty()) {
    throw InputError{path + ": not an image"};
  }
  return image;
}

pa::JsonValue image_line(const std::string& path,
                         const std::vector<gp::ProbeSpec>& probes,
                         const gp::TemplateStore& templates,
                         const gp::OcrModelFolder& ocr_model,
                         const gp::Viewport& viewport, double t_ms,
                         std::vector<gp::FrameProbe>& mapped_probes,
                         cv::Size& mapped_size) {
  const cv::Mat image = load_image(path);
  if (mapped_probes.empty() || image.size() != mapped_size) {
    mapped_probes.clear();
    mapped_probes.reserve(probes.size());
    for (const gp::ProbeSpec& probe : probes) {
      try {
        mapped_probes.push_back(gp::map_probe(
            probe, templates, viewport, image.cols, image.rows, {}, ocr_model));
      } catch (const gp::RpcError& error) {
        throw InputError{path + ": " + error.what()};
      }
    }
    mapped_size = image.size();
  }
  std::vector<std::pair<std::string, gp::ProbeResult>> results;
  for (gp::FrameProbe& mapped : mapped_probes) {
    if (std::optional<gp::ProbeResult> result =
            gp::evaluate_probe(mapped, image, t_ms)) {
      results.emplace_back(mapped.spec.id, std::move(*result));
    }
  }
  pa::JsonObject line;
  line["image"] = path;
  line["probes"] = gp::probe_results_json(results);
  return line;
}

}  // namespace

int main(int argc, char** argv) {
  std::string spec_path;
  std::vector<std::string> image_paths;
  double dt_ms = 0.0;
  gp::OcrModelFolder ocr_model;
  constexpr int kGbaWidth = 240;
  constexpr int kGbaHeight = 160;
  gp::Viewport viewport{gp::Box{0, 0, 1, 1}, kGbaWidth, kGbaHeight};
  for (int i = 1; i < argc; i++) {
    const std::string_view arg = argv[i];
    const bool has_value = i + 1 < argc;
    if (arg == "--spec" && has_value) {
      spec_path = argv[++i];
    } else if (arg == "--viewport" && has_value) {
      const std::optional<gp::Viewport> parsed =
          gp::parse_viewport(argv[++i], viewport);
      if (!parsed) {
        return usage();
      }
      viewport = *parsed;
    } else if (arg == "--game-size" && has_value) {
      if (!parse_game_size(argv[++i], viewport)) {
        return usage();
      }
    } else if (arg == "--ocr-model" && has_value) {
      ocr_model = gp::OcrModelFolder(argv[++i]);
    } else if (arg == "--dt-ms" && has_value) {
      if (!parse_dt_ms(argv[++i], dt_ms)) {
        return usage();
      }
    } else if (arg.starts_with("--")) {
      return usage();
    } else {
      image_paths.emplace_back(arg);
    }
  }
  if (spec_path.empty() || image_paths.empty()) {
    return usage();
  }

  try {
    gp::TemplateStore templates;
    const std::vector<gp::ProbeSpec> probes = load_probes(spec_path, templates);
    std::vector<gp::FrameProbe> mapped_probes;
    cv::Size mapped_size;
    for (std::size_t index = 0; index < image_paths.size(); index++) {
      const double t_ms = static_cast<double>(index) * dt_ms;
      const std::string line =
          gp::to_line(image_line(image_paths[index], probes, templates,
                                 ocr_model, viewport, t_ms, mapped_probes,
                                 mapped_size)) +
          "\n";
      std::fputs(line.c_str(), stdout);
    }
    // Flush here rather than at exit: on Windows the exit-time flush comes
    // after the DLLs' teardown and is sometimes lost, with the exit code
    // still 0.
    if (std::fflush(stdout) != 0) {
      std::fputs("probe_images: cannot write the output\n", stderr);
      return 1;
    }
    return 0;
  } catch (const InputError& error) {
    std::fprintf(stderr, "probe_images: %s\n", error.message.c_str());
  } catch (const gp::RpcError& error) {
    std::fprintf(stderr, "probe_images: %s: %s\n", spec_path.c_str(),
                 error.what());
  } catch (const pa::Exception& error) {
    std::fprintf(stderr, "probe_images: %s\n", error.message().c_str());
  }
  return 1;
}
