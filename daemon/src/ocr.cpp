#include "ocr.h"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <exception>
#include <opencv2/imgproc.hpp>
#include <sstream>
#include <stdexcept>

#include "Common/Cpp/Filesystem/FileIO.h"
#include "Common/Cpp/Filesystem/FilePath.h"
#include "onnx_input_shape.h"

namespace gamepilot {

namespace pa = PokemonAutomation;

namespace {

constexpr int kInputHeight = 48;
// Every line is given at one width (see onnx_input_shape.h), the one the
// models are trained at; a line longer than 6.7 times its height is squeezed.
constexpr int kInputWidth = 320;

}  // namespace

cv::Mat ocr_input(const cv::Mat& line, bool invert) {
  cv::Mat shown = line;
  if (invert) {
    cv::bitwise_not(line, shown);
  }
  const int width = std::clamp(
      static_cast<int>(std::lround(static_cast<double>(kInputHeight) *
                                   line.cols / line.rows)),
      1, kInputWidth);
  cv::Mat scaled;
  cv::resize(shown, scaled, cv::Size(width, kInputHeight), 0, 0,
             cv::INTER_LINEAR);
  constexpr double kHalfRange = 127.5;
  scaled.convertTo(scaled, CV_32FC3, 1.0 / kHalfRange, -1.0);
  cv::Mat padded = cv::Mat::zeros(kInputHeight, kInputWidth, CV_32FC3);
  scaled.copyTo(padded(cv::Rect(0, 0, width, kInputHeight)));
  return cv::dnn::blobFromImage(padded);
}

OcrText decode_ocr_scores(const cv::Mat& scores,
                          const std::vector<std::string>& characters) {
  OcrText read;
  double sum = 0;
  int kept = 0;
  int previous = 0;
  for (int step = 0; step < scores.rows; ++step) {
    cv::Point best;
    double score = 0;
    cv::minMaxLoc(scores.row(step), nullptr, &score, nullptr, &best);
    if (best.x != 0 && best.x != previous) {
      read.text += characters.at(static_cast<std::size_t>(best.x));
      sum += score;
      ++kept;
    }
    previous = best.x;
  }
  read.confidence = kept == 0 ? 0 : sum / kept;
  return read;
}

std::vector<std::string> ocr_characters(const std::string& dictionary) {
  std::vector<std::string> characters{""};
  std::istringstream lines(dictionary);
  for (std::string line; std::getline(lines, line);) {
    if (!line.empty() && line.back() == '\r') {
      line.pop_back();
    }
    characters.push_back(line);
  }
  characters.emplace_back(" ");
  return characters;
}

OcrModel::OcrModel(const std::string& folder) {
  const auto bytes_of = [&folder](const char* name) {
    const std::string path = (pa::Filesystem::Path(folder) / name).string();
    std::string bytes;
    if (!pa::file_to_string(path, bytes)) {
      throw std::runtime_error("cannot read " + path);
    }
    return bytes;
  };
  characters_ = ocr_characters(bytes_of("dict.txt"));
  constexpr int kChannels = 3;
  const std::string net = with_onnx_input_shape(
      bytes_of("rec.onnx"), {1, kChannels, kInputHeight, kInputWidth});
  net_ = cv::dnn::readNetFromONNX(net.data(), net.size());
  const cv::Mat scores =
      scores_of(cv::Mat::zeros(kInputHeight, kInputWidth, CV_8UC3), false);
  if (scores.cols != static_cast<int>(characters_.size())) {
    throw std::runtime_error("rec.onnx and dict.txt do not match in " + folder);
  }
}

cv::Mat OcrModel::scores_of(const cv::Mat& line, bool invert) const {
  const cv::Mat input = ocr_input(line, invert);
  const std::lock_guard<std::mutex> lock(mutex_);
  net_.setInput(input);
  const cv::Mat output = net_.forward();
  if (output.dims != 3) {
    throw std::runtime_error("rec.onnx is not a text recognition model");
  }
  return output.reshape(1, output.size[1]).clone();
}

OcrText OcrModel::read(const cv::Mat& line, bool invert) const {
  try {
    return decode_ocr_scores(scores_of(line, invert), characters_);
  } catch (const std::exception& error) {
    std::fprintf(stderr, "daemon: a line of text was not read: %s\n",
                 error.what());
    return {};
  }
}

std::shared_ptr<const OcrModel> OcrModelFolder::model() const {
  if (folder_.empty()) {
    throw std::runtime_error("no OCR model: start the daemon with --ocr-model");
  }
  if (!model_) {
    model_ = std::make_shared<const OcrModel>(folder_);
  }
  return model_;
}

}  // namespace gamepilot
