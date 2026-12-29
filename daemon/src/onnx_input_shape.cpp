#include "onnx_input_shape.h"

#include <cstddef>
#include <cstdint>
#include <span>
#include <stdexcept>

namespace gamepilot {

namespace {

// Protobuf's encoding: a message is a list of fields, each a varint tag
// (number << 3 | wire type) and its value.
constexpr unsigned kVarint = 0;
constexpr unsigned kFixed64 = 1;
constexpr unsigned kBytes = 2;
constexpr unsigned kFixed32 = 5;
constexpr unsigned kVarintBits = 7;
constexpr unsigned kMoreBytes = 1U << kVarintBits;

// onnx.proto: ModelProto.graph, GraphProto.input, ValueInfoProto.type,
// TypeProto.tensor_type, Tensor.shape; then TensorShapeProto.dim, whose
// Dimension has dim_value.
constexpr unsigned kPathToShape[] = {7, 11, 2, 1, 2};
constexpr unsigned kDim = 1;
constexpr unsigned kDimValue = 1;

std::string_view take(std::string_view& from, std::uint64_t count) {
  if (count > from.size()) {
    throw std::runtime_error("not an ONNX model: a field runs past its end");
  }
  const std::string_view taken =
      from.substr(0, static_cast<std::size_t>(count));
  from.remove_prefix(taken.size());
  return taken;
}

std::uint64_t take_varint(std::string_view& from) {
  constexpr unsigned kMostBits = 64;
  std::uint64_t value = 0;
  for (unsigned shift = 0; shift < kMostBits; shift += kVarintBits) {
    const auto byte = static_cast<unsigned char>(take(from, 1).front());
    value |= static_cast<std::uint64_t>(byte & (kMoreBytes - 1)) << shift;
    if (byte < kMoreBytes) {
      return value;
    }
  }
  throw std::runtime_error("not an ONNX model: a number is too long");
}

void add_varint(std::string& to, std::uint64_t value) {
  for (; value >= kMoreBytes; value >>= kVarintBits) {
    to.push_back(static_cast<char>(value % kMoreBytes + kMoreBytes));
  }
  to.push_back(static_cast<char>(value));
}

void add_bytes_field(std::string& to, unsigned number, std::string_view bytes) {
  add_varint(to, number << 3U | kBytes);
  add_varint(to, bytes.size());
  to += bytes;
}

std::string shape_message(const std::vector<int>& shape) {
  std::string message;
  for (const int size : shape) {
    std::string dim;
    add_varint(dim, kDimValue << 3U | kVarint);
    add_varint(dim, static_cast<std::uint64_t>(size));
    add_bytes_field(message, kDim, dim);
  }
  return message;
}

// `message` with the messages at `path` (field numbers, outermost first)
// replaced.
std::string with_replaced(std::string_view message,
                          std::span<const unsigned> path,
                          const std::string& replacement) {
  if (path.empty()) {
    return replacement;
  }
  std::string changed;
  changed.reserve(message.size());
  while (!message.empty()) {
    const std::string_view field = message;
    const std::uint64_t tag = take_varint(message);
    const unsigned wire_type = static_cast<unsigned>(tag & 7U);
    if (wire_type == kBytes) {
      const std::string_view bytes = take(message, take_varint(message));
      if (tag >> 3U == path.front()) {
        add_bytes_field(changed, path.front(),
                        with_replaced(bytes, path.subspan(1), replacement));
        continue;
      }
    } else if (wire_type == kVarint) {
      take_varint(message);
    } else if (wire_type == kFixed64 || wire_type == kFixed32) {
      take(message, wire_type == kFixed64 ? 8 : 4);
    } else {
      throw std::runtime_error("not an ONNX model: an unknown field type");
    }
    changed += field.substr(0, field.size() - message.size());
  }
  return changed;
}

}  // namespace

std::string with_onnx_input_shape(std::string_view model,
                                  const std::vector<int>& shape) {
  return with_replaced(model, kPathToShape, shape_message(shape));
}

}  // namespace gamepilot
