#ifndef RUNNER_NATIVE_BRIDGE_UTILS_H_
#define RUNNER_NATIVE_BRIDGE_UTILS_H_

#include <flutter/encodable_value.h>

#include <cstdint>
#include <string>

namespace mhxy {

const flutter::EncodableMap* ValueAsMap(const flutter::EncodableValue& value);
const flutter::EncodableList* ValueAsList(const flutter::EncodableValue& value);

int64_t ValueInt(const flutter::EncodableValue& value, int64_t fallback = 0);
double ValueDouble(const flutter::EncodableValue& value, double fallback = 0.0);

std::string MapString(const flutter::EncodableMap& map,
                      const char* key,
                      const std::string& fallback = std::string());
int64_t MapInt(const flutter::EncodableMap& map,
               const char* key,
               int64_t fallback = 0);
double MapDouble(const flutter::EncodableMap& map,
                 const char* key,
                 double fallback = 0.0);
bool MapBool(const flutter::EncodableMap& map,
             const char* key,
             bool fallback = false);

// Flutter 的 StandardMessageCodec 在 Windows 侧用 UTF-8 传递字符串。
std::wstring Utf8ToWide(const std::string& utf8);
std::string WideToUtf8(const std::wstring& wide);

}  // namespace mhxy

#endif  // RUNNER_NATIVE_BRIDGE_UTILS_H_
