// core.ocr@1 without a model: what the model is given, how its scores become
// text, and what a daemon started without one says.

#include "ocr.h"

#include <cmath>
#include <opencv2/core.hpp>
#include <stdexcept>
#include <string>
#include <vector>

#include "check.h"
#include "onnx_input_shape.h"
#include "probe_evaluation.h"
#include "rpc.h"

using namespace gamepilot;

namespace {

void check_input() {
  // 96 x 24 white: 192 x 48 at the model's height, the rest empty.
  const cv::Mat line(24, 96, CV_8UC3, cv::Scalar(255, 255, 255));
  const cv::Mat input = ocr_input(line, false);
  CHECK(input.dims == 4 && input.size[0] == 1 && input.size[1] == 3 &&
        input.size[2] == 48 && input.size[3] == 320);
  const auto value = [](const cv::Mat& blob, int y, int x) {
    const int at[] = {0, 0, y, x};
    return blob.at<float>(at);
  };
  const auto near = [](float is, float want) {
    return std::abs(is - want) < 1e-5F;
  };
  CHECK(near(value(input, 0, 0), 1) && near(value(input, 47, 191), 1));
  CHECK(value(input, 0, 192) == 0);
  const cv::Mat negative = ocr_input(line, true);
  CHECK(near(value(negative, 0, 0), -1) && value(negative, 0, 192) == 0);
  // 1000 x 48 is too long: all of it is squeezed in.
  cv::Mat wide(48, 1000, CV_8UC3, cv::Scalar(255, 255, 255));
  wide.colRange(900, 1000).setTo(cv::Scalar(0, 0, 0));
  const cv::Mat squeezed = ocr_input(wide, false);
  CHECK(squeezed.size[3] == 320 && near(value(squeezed, 0, 280), 1) &&
        near(value(squeezed, 0, 319), -1));
}

void check_scores() {
  const std::vector<std::string> characters = ocr_characters("a\r\nb\n");
  CHECK((characters == std::vector<std::string>{"", "a", "b", " "}));
  // a a blank a b space: the repeat goes, the a after a blank stays.
  float probabilities[6][4] = {{0, 1, 0, 0},       {0, 0.5F, 0, 0},
                               {1, 0, 0, 0},       {0, 0.5F, 0.25F, 0},
                               {0, 0, 0.75F, 0},   {0, 0, 0, 0.75F}};
  const cv::Mat scores(6, 4, CV_32F, probabilities);
  const OcrText read = decode_ocr_scores(scores, characters);
  CHECK(read.text == "aab ");
  CHECK(read.confidence == 0.75);
  const OcrText none = decode_ocr_scores(scores.row(2), characters);
  CHECK(none.text.empty() && none.confidence == 0);
}

// A message of one field, `number`, holding `bytes` (both under 128).
std::string field(int number, const std::string& bytes) {
  return std::string{static_cast<char>(number * 8 + 2),
                     static_cast<char>(bytes.size())} +
         bytes;
}

void check_input_shape() {
  // graph { input { name: "x" type { tensor_type { elem_type: 1 shape } } } },
  // between the model's ir_version and a field after the graph.
  const auto model = [](const std::string& shape) {
    const std::string tensor = "\x08\x01" + field(2, shape);
    const std::string input = field(1, "x") + field(2, field(1, tensor));
    return "\x08\x0a" + field(7, field(2, "graph") + field(11, input)) +
           field(8, "opset");
  };
  const std::string open = field(1, field(2, "N")) + field(1, "\x08\x03");
  const std::string known = field(1, "\x08\x01") + field(1, "\x08\x80\x05");
  CHECK(with_onnx_input_shape(model(open), {1, 640}) == model(known));
  const auto refused = [](const std::string& bytes) {
    try {
      with_onnx_input_shape(bytes, {1});
    } catch (const std::runtime_error&) {
      return true;
    }
    return false;
  };
  CHECK(refused(model(open).substr(0, 20)));
  CHECK(refused("\x0b"));
}

// The message of the error `probe`'s subscribe gets from this model folder.
std::string refusal(const OcrModelFolder& folder) {
  const ProbeSpec probe{.id = "line",
                        .kind = std::string(kOcrKind),
                        .box = Box{0, 0, 1, 1},
                        .delivery = "latest"};
  try {
    map_probe(probe, TemplateStore{}, Viewport{}, 240, 160, {}, folder);
  } catch (const RpcError& error) {
    return error.code() == kInvalidParams ? error.what() : "another code";
  }
  return "";
}

void check_no_model() {
  CHECK(refusal({}).find("--ocr-model") != std::string::npos);
  CHECK(refusal(OcrModelFolder("no-such-folder")).find("dict.txt") !=
        std::string::npos);
}

}  // namespace

int main() {
  check_input();
  check_scores();
  check_input_shape();
  check_no_model();
  return TEST_RESULT();
}
