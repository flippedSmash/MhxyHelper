#include "native_bridge_utils.h"

#include <windows.h>

#include <variant>

namespace mhxy {

const flutter::EncodableMap* ValueAsMap(const flutter::EncodableValue& value) {
  return std::get_if<flutter::EncodableMap>(&value);
}

const flutter::EncodableList* ValueAsList(const flutter::EncodableValue& value) {
  return std::get_if<flutter::EncodableList>(&value);
}

int64_t ValueInt(const flutter::EncodableValue& value, int64_t fallback) {
  if (const auto* v = std::get_if<int32_t>(&value)) return *v;
  if (const auto* v = std::get_if<int64_t>(&value)) return *v;
  if (const auto* v = std::get_if<uint8_t>(&value)) return *v;
  if (const auto* v = std::get_if<double>(&value)) return static_cast<int64_t>(*v);
  return fallback;
}

double ValueDouble(const flutter::EncodableValue& value, double fallback) {
  if (const auto* v = std::get_if<double>(&value)) return *v;
  if (const auto* v = std::get_if<int32_t>(&value)) return static_cast<double>(*v);
  if (const auto* v = std::get_if<int64_t>(&value)) return static_cast<double>(*v);
  if (const auto* v = std::get_if<uint8_t>(&value)) return static_cast<double>(*v);
  return fallback;
}

std::string MapString(const flutter::EncodableMap& map,
                      const char* key,
                      const std::string& fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* v = std::get_if<std::string>(&it->second)) return *v;
  return fallback;
}

int64_t MapInt(const flutter::EncodableMap& map,
               const char* key,
               int64_t fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  return ValueInt(it->second, fallback);
}

double MapDouble(const flutter::EncodableMap& map,
                 const char* key,
                 double fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  return ValueDouble(it->second, fallback);
}

bool MapBool(const flutter::EncodableMap& map,
             const char* key,
             bool fallback) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* v = std::get_if<bool>(&it->second)) return *v;
  return fallback;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  const int size = ::MultiByteToWideChar(
      CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()), nullptr, 0);
  if (size <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(size), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), size);
  return out;
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return std::string();
  const int size = ::WideCharToMultiByte(
      CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
      nullptr, 0, nullptr, nullptr);
  if (size <= 0) return std::string();
  std::string out(static_cast<size_t>(size), '\0');
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                        out.data(), size, nullptr, nullptr);
  return out;
}

}  // namespace mhxy
