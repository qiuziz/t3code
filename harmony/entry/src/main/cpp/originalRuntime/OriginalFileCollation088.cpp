#include "OriginalFileCollation088.h"

#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <unicode/ucol.h>
#include <unicode/ucal.h>
#include <unicode/uloc.h>

#include <array>
#include <cstdint>
#include <limits>
#include <memory>
#include <string>
#include <string_view>
#include <type_traits>
#include <utility>

namespace t3::harmony::original {
namespace {
namespace jsi = facebook::jsi;
constexpr auto kModule = "T3OriginalFileCollation";
constexpr auto kUnavailable = "E_ORIGINAL_FILE_COLLATION_UNAVAILABLE";
constexpr size_t kLocaleTagMax = 128;
constexpr size_t kTimeZoneMax = 128;
constexpr auto kTimeZoneUnavailable = "E_ORIGINAL_SYSTEM_TIME_ZONE_UNAVAILABLE";

[[noreturn]] void unavailable(jsi::Runtime& runtime) {
  // Never include file names, input, locale or an ArkTS exception in a message.
  throw jsi::JSError(runtime, kUnavailable);
}

bool isKnownSystemTimeZone(const std::string& actual) {
  if (actual.empty() || actual.size() > kTimeZoneMax || actual == "Etc/Unknown") return false;
  bool hasComponent = false;
  for (const auto c : actual) {
    if (c == '/') {
      if (!hasComponent) return false;
      hasComponent = false;
      continue;
    }
    if ((c < 'A' || c > 'Z') && (c < 'a' || c > 'z') &&
        (c < '0' || c > '9') && c != '_' && c != '+' && c != '-') return false;
    hasComponent = true;
  }
  if (!hasComponent) return false;

  // Verify an actual IANA/system ID with the same platform ICU as collation.
  // This is metadata validation only: do not open or resolve a file and do
  // not change either the device zone or the app's preferences.
  static_assert(std::is_same_v<UChar, char16_t>);
  const std::u16string asciiUtf16(actual.begin(), actual.end());
  std::array<UChar, 256> canonical{};
  UBool isSystem = false;
  UErrorCode code = U_ZERO_ERROR;
  const auto length = ucal_getCanonicalTimeZoneID(
      asciiUtf16.data(), static_cast<int32_t>(asciiUtf16.size()), canonical.data(),
      static_cast<int32_t>(canonical.size()), &isSystem, &code);
  // Preserve the true input zone/known alias instead of returning an
  // invented default or a fixed offset.
  return isSystem && U_SUCCESS(code) && length > 0 && length < static_cast<int32_t>(canonical.size());
}

bool validTagShape(std::string_view tag) {
  if (tag.empty() || tag.size() > kLocaleTagMax) return false;
  const auto primary = tag.substr(0, tag.find('-'));
  if (primary.size() < 2 || primary.size() > 8) return false;
  std::string asciiPrimary;
  for (const auto c : primary) {
    if (c >= 'A' && c <= 'Z') asciiPrimary.push_back(static_cast<char>(c + ('a' - 'A')));
    else if (c >= 'a' && c <= 'z') asciiPrimary.push_back(c);
    else return false;
  }
  if (asciiPrimary == "und" || asciiPrimary == "root") return false;
  for (const char c : tag) {
    if ((c < 'A' || c > 'Z') && (c < 'a' || c > 'z') &&
        (c < '0' || c > '9') && c != '-') return false;
  }
  return true;
}

using Collation = std::unique_ptr<UCollator, decltype(&ucol_close)>;

Collation openOriginalOrdering(const std::string& systemTag) {
  Collation invalid(nullptr, &ucol_close);
  if (!validTagShape(systemTag)) return invalid;
  std::array<char, 256> icuLocale{};
  int32_t parsed = 0;
  UErrorCode code = U_ZERO_ERROR;
  const int32_t len = uloc_forLanguageTag(
      systemTag.c_str(), icuLocale.data(), static_cast<int32_t>(icuLocale.size()), &parsed, &code);
  if (U_FAILURE(code) || parsed != static_cast<int32_t>(systemTag.size()) ||
      len <= 0 || len >= static_cast<int32_t>(icuLocale.size())) return invalid;

  code = U_ZERO_ERROR;
  Collation collator(ucol_open(icuLocale.data(), &code), &ucol_close);
  // ICU may resolve serving locale data via an extension/territory fallback.
  // Preserve real ICU resolution; reject a true error, never invent a comparator.
  if (!collator || U_FAILURE(code)) return invalid;

  code = U_ZERO_ERROR;
  ucol_setAttribute(collator.get(), UCOL_NUMERIC_COLLATION, UCOL_ON, &code);
  ucol_setAttribute(collator.get(), UCOL_STRENGTH, UCOL_PRIMARY, &code);
  ucol_setAttribute(collator.get(), UCOL_CASE_LEVEL, UCOL_OFF, &code);
  ucol_setAttribute(collator.get(), UCOL_NORMALIZATION_MODE, UCOL_ON, &code);
  return U_SUCCESS(code) ? std::move(collator) : std::move(invalid);
}

int originalCompare(UCollator* collator, std::u16string_view left, std::u16string_view right) {
  // Harmony SDK's exact C++ ICU type and our pinned JSI string use the same UTF-16
  // representation. Pass lengths, not a NUL-terminated path or an OS file handle.
  static_assert(std::is_same_v<UChar, char16_t>);
  const auto order = ucol_strcoll(
      collator, left.data(), static_cast<int32_t>(left.size()),
      right.data(), static_cast<int32_t>(right.size()));
  return order == UCOL_LESS ? -1 : order == UCOL_GREATER ? 1 : 0;
}

class OriginalFileCollation088 final : public rnoh::ArkTSTurboModule {
 public:
  explicit OriginalFileCollation088(const rnoh::ArkTSTurboModule::Context& context)
      : ArkTSTurboModule(context, kModule), owner_(context.safeInstance), executor_(context.taskExecutor) {
    methodMap_["getSystemLocale"] = {0,
        +[](jsi::Runtime& runtime, facebook::react::TurboModule& base, const jsi::Value*, size_t count)
            -> jsi::Value {
          return static_cast<OriginalFileCollation088&>(base).systemLocale(runtime, count);
        }};
    methodMap_["getSystemTimeZone"] = {0,
        +[](jsi::Runtime& runtime, facebook::react::TurboModule& base, const jsi::Value*, size_t count)
            -> jsi::Value {
          return static_cast<OriginalFileCollation088&>(base).systemTimeZone(runtime, count);
        }};
    methodMap_["compare"] = {3,
        +[](jsi::Runtime& runtime, facebook::react::TurboModule& base, const jsi::Value* args, size_t count)
            -> jsi::Value {
          return static_cast<OriginalFileCollation088&>(base).compareNames(runtime, args, count);
        }};
  }

 private:
  void requireOwner(jsi::Runtime& runtime, const char* error = kUnavailable) {
    const auto executor = executor_.lock();
    if (!executor || !executor->isOnTaskThread(rnoh::TaskThread::JS) || !owner_.lock() ||
        (runtime_ && runtime_ != &runtime)) throw jsi::JSError(runtime, error);
    runtime_ = &runtime; // identity only, never shared or dereferenced.
  }

  jsi::Value systemLocale(jsi::Runtime& runtime, size_t count) {
    requireOwner(runtime);
    if (count != 0) unavailable(runtime);
    // An earlier witness must not authorize compares after a failed refresh.
    const auto previous = std::exchange(currentTag_, {});
    auto locale = [&]() -> std::string {
      try {
        auto resolved = ArkTSTurboModule::call(runtime, "getSystemLocale", nullptr, 0);
        return resolved.isString() ? resolved.getString(runtime).utf8(runtime) : std::string{};
      } catch (...) {
        return {};
      }
    }();
    requireOwner(runtime); // The peer may have been torn down while MAIN answered.
    if (locale != previous || !order_) order_ = openOriginalOrdering(locale);
    if (!order_ || locale.empty()) unavailable(runtime);
    currentTag_ = std::move(locale);
    return jsi::String::createFromUtf8(runtime, currentTag_);
  }

  jsi::Value systemTimeZone(jsi::Runtime& runtime, size_t count) {
    requireOwner(runtime, kTimeZoneUnavailable);
    if (count != 0) throw jsi::JSError(runtime, kTimeZoneUnavailable);
    const auto actual = [&]() -> std::string {
      try {
        const auto result = ArkTSTurboModule::call(runtime, "getSystemTimeZone", nullptr, 0);
        return result.isString() ? result.getString(runtime).utf8(runtime) : std::string{};
      } catch (...) {
        return {};
      }
    }();
    requireOwner(runtime, kTimeZoneUnavailable);
    if (!isKnownSystemTimeZone(actual)) throw jsi::JSError(runtime, kTimeZoneUnavailable);
    return jsi::String::createFromUtf8(runtime, actual);
  }

  jsi::Value compareNames(jsi::Runtime& runtime, const jsi::Value* args, size_t count) {
    requireOwner(runtime);
    if (!args || count != 3 || !order_ || currentTag_.empty() ||
        !args[0].isString() || !args[1].isString() || !args[2].isString() ||
        args[0].getString(runtime).utf8(runtime) != currentTag_) unavailable(runtime);
    const auto left = args[1].getString(runtime).utf16(runtime);
    const auto right = args[2].getString(runtime).utf16(runtime);
    constexpr auto capacity = static_cast<size_t>(std::numeric_limits<int32_t>::max());
    if (left.size() > capacity || right.size() > capacity) unavailable(runtime);
    return jsi::Value(originalCompare(order_.get(), left, right));
  }

  rnoh::RNInstance::SafeWeak owner_;
  rnoh::TaskExecutor::Weak executor_;
  jsi::Runtime* runtime_ = nullptr;
  std::string currentTag_;
  Collation order_{nullptr, &ucol_close};
};

class OriginalFileCollationFactory088 final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    // Stock RNOH treats an ArkTS-backed module returned without an ArkTS peer as
    // fatal. Reject before constructing it; the lazy JS consumer reports unavailable.
    if (name != kModule || !context.taskExecutor || !context.jsInvoker ||
        !context.safeInstance.lock() || !context.env || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) return nullptr;
    return std::make_shared<OriginalFileCollation088>(context);
  }
};

class OriginalFileCollationPackage088 final : public rnoh::Package {
 public:
  explicit OriginalFileCollationPackage088(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalFileCollationFactory088>();
  }
};
} // namespace

rnoh::Package::Shared makeOriginalFileCollation088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalFileCollationPackage088>(std::move(context));
}
} // namespace t3::harmony::original
