// Base64 (RFC 4648, standard alphabet, padded) for template and point
// map uploads and core.gray_pixels@1 and core.pixel_shifts@1 results.

#pragma once

#include <optional>
#include <string>
#include <string_view>

namespace gamepilot {

// `bytes` as padded standard base64.
std::string encode_base64(std::string_view bytes);

// The bytes `text` encodes; nullopt if it is not padded standard base64.
std::optional<std::string> decode_base64(std::string_view text);

}  // namespace gamepilot
