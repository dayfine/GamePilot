// core.ocr@1: the text of one line in a picture, read by a PaddleOCR
// recognition model (rec.onnx and dict.txt, as Packages' Resources/PaddleOCR
// has them) through OpenCV's dnn module. After Arduino-Source's
// ML_PaddleOCRPipeline.cpp: the line scaled to the model's height, its scores
// decoded greedily (CTC). Unlike it, the box is read as given (the C++ crops it
// to the text and pads a narrow crop), and a long line is squeezed into the
// fixed 320 columns (the C++ widens the input): a probe's box should be tight
// around one short line.

#pragma once

#include <memory>
#include <mutex>
#include <opencv2/core.hpp>
#include <opencv2/dnn.hpp>
#include <string>
#include <utility>
#include <vector>

#include "probes.h"

namespace gamepilot {

// The model's input for a BGR line: 1 x 3 x 48 x 320 floats in [-1, 1], the
// line at its own aspect from the left (squeezed when it is too long) and 0 to
// its right. `invert` takes the negative first, for light text on a coloured
// ground.
cv::Mat ocr_input(const cv::Mat& line, bool invert);

// The text of `scores`, a steps x characters matrix of probabilities whose
// column 0 is the blank: each step's best character, repeats and blanks
// dropped, with the mean probability of those kept (0 for no text).
OcrText decode_ocr_scores(const cv::Mat& scores,
                          const std::vector<std::string>& characters);

// The lines of a dict.txt as `scores`' columns: the blank first, the space
// last.
std::vector<std::string> ocr_characters(const std::string& dictionary);

class OcrModel {
 public:
  // Loads the model in `folder` and reads an empty picture with it. Throws a
  // std::exception (OpenCV's own among them) if it cannot.
  explicit OcrModel(const std::string& folder);

  // The text of a BGR picture of one line; none, and a line on stderr, when
  // the read fails. One read at a time.
  OcrText read(const cv::Mat& line, bool invert) const;

 private:
  // The steps x characters probabilities.
  cv::Mat scores_of(const cv::Mat& line, bool invert) const;

  std::vector<std::string> characters_;
  mutable std::mutex mutex_;  // a forward pass changes the net
  mutable cv::dnn::Net net_;
};

// The model of the folder a daemon was started with (--ocr-model), loaded once:
// by the server at its start, else by the first probe that needs it.
class OcrModelFolder {
 public:
  OcrModelFolder() = default;  // none
  explicit OcrModelFolder(std::string folder) : folder_(std::move(folder)) {}

  // Throws a std::exception without a folder or if it cannot be loaded.
  std::shared_ptr<const OcrModel> model() const;

 private:
  std::string folder_;
  mutable std::shared_ptr<const OcrModel> model_;
};

}  // namespace gamepilot
