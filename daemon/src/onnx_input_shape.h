// An ONNX model with its input's shape written in. OpenCV 4's importer needs
// every size of the input known when it loads a model; PaddleOCR's models
// leave the batch and the width open.

#pragma once

#include <string>
#include <string_view>
#include <vector>

namespace gamepilot {

// `model` (the bytes of an .onnx file) with the shape of each of its graph's
// inputs set to `shape`, the rest as it was. Throws std::runtime_error on bytes
// that are no protobuf message.
std::string with_onnx_input_shape(std::string_view model,
                                  const std::vector<int>& shape);

}  // namespace gamepilot
