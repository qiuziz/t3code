#pragma once

#include "RNOH/TurboModule.h"

#include <CryptoArchitectureKit/crypto_digest.h>
#include <sys/random.h>
#include <array>
#include <cerrno>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <functional>
#include <memory>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

namespace t3::harmony::original {
namespace mobile_expo {
namespace jsi = facebook::jsi;
using OwnerCheck = std::function<bool(jsi::Runtime&)>;

struct PublicApplicationInfo {
  std::string bundleName;
  std::string versionName;
  int64_t versionCode;
  bool embedded;
  std::string installedScheme;
};
using PublicInfoReader = std::function<PublicApplicationInfo()>;


inline void fillRandom(uint8_t* bytes, size_t size) {
  for (size_t done = 0; done < size; ) {
    const auto n = getrandom(bytes + done, size - done, 0);
    if (n < 0 && errno == EINTR) continue;
    if (n <= 0) throw std::runtime_error("ExpoCrypto: OS random unavailable");
    done += static_cast<size_t>(n);
  }
}

inline std::string hex(const uint8_t* bytes, size_t count) {
  constexpr char digits[] = "0123456789abcdef";
  std::string result;
  result.reserve(count * 2);
  for (size_t i = 0; i < count; ++i) {
    result.push_back(digits[bytes[i] >> 4]);
    result.push_back(digits[bytes[i] & 15]);
  }
  return result;
}

inline std::string uuid() {
  std::array<uint8_t,16> value{};
  fillRandom(value.data(), value.size());
  value[6] = static_cast<uint8_t>((value[6] & 0x0f) | 0x40);
  value[8] = static_cast<uint8_t>((value[8] & 0x3f) | 0x80);
  auto raw = hex(value.data(), value.size());
  return raw.substr(0,8) + "-" + raw.substr(8,4) + "-" + raw.substr(12,4) +
      "-" + raw.substr(16,4) + "-" + raw.substr(20,12);
}

inline std::string base64(const uint8_t* bytes, size_t count) {
  constexpr char digits[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string result;
  result.reserve(((count + 2) / 3) * 4);
  for (size_t i = 0; i < count; i += 3) {
    const bool second = i + 1 < count, third = i + 2 < count;
    const uint32_t bits = (uint32_t(bytes[i]) << 16) |
      (second ? (uint32_t(bytes[i+1]) << 8) : 0) | (third ? bytes[i+2] : 0);
    result.push_back(digits[(bits >> 18) & 63]);
    result.push_back(digits[(bits >> 12) & 63]);
    result.push_back(second ? digits[(bits >> 6) & 63] : '=');
    result.push_back(third ? digits[bits & 63] : '=');
  }
  return result;
}

inline std::vector<uint8_t> digest(const std::string& algorithm, uint8_t* data, size_t size) {
  const char* sdk = nullptr;
  size_t expected = 0;
  if (algorithm == "SHA-1") { sdk = "SHA1"; expected = 20; }
  else if (algorithm == "SHA-256") { sdk = "SHA256"; expected = 32; }
  else if (algorithm == "SHA-384") { sdk = "SHA384"; expected = 48; }
  else if (algorithm == "SHA-512") { sdk = "SHA512"; expected = 64; }
  else if (algorithm == "MD5") { sdk = "MD5"; expected = 16; }
  else throw std::runtime_error("ExpoCrypto: unsupported digest algorithm");
  OH_CryptoDigest* pointer = nullptr;
  const auto status = OH_CryptoDigest_Create(sdk, &pointer);
  const std::unique_ptr<OH_CryptoDigest,decltype(&OH_DigestCrypto_Destroy)> operation(
      pointer, OH_DigestCrypto_Destroy);
  if (status != CRYPTO_SUCCESS || !operation) throw std::runtime_error("ExpoCrypto: digest create failed");
  if (size != 0) {
    Crypto_DataBlob input{data,size};
    if (OH_CryptoDigest_Update(operation.get(), &input) != CRYPTO_SUCCESS) {
      throw std::runtime_error("ExpoCrypto: digest update failed");
    }
  }
  struct Output {
    Crypto_DataBlob blob{};
    ~Output() { if (blob.data) OH_Crypto_FreeDataBlob(&blob); }
  } result;
  if (OH_CryptoDigest_Final(operation.get(), &result.blob) != CRYPTO_SUCCESS ||
      result.blob.len != expected || !result.blob.data) {
    throw std::runtime_error("ExpoCrypto: digest final failed");
  }
  return std::vector<uint8_t>(result.blob.data,result.blob.data + result.blob.len);
}

struct ByteView {
  jsi::ArrayBuffer buffer;
  size_t offset;
  size_t length;
  uint8_t* bytes(jsi::Runtime& rt) { return length ? buffer.data(rt) + offset : nullptr; }
};

inline ByteView byteView(jsi::Runtime& rt, const jsi::Value& value) {
  if (!value.isObject()) throw jsi::JSError(rt, "ExpoCrypto: expected Uint8Array");
  auto object = value.asObject(rt);
  if (!object.instanceOf(rt, rt.global().getPropertyAsFunction(rt,"Uint8Array"))) {
    throw jsi::JSError(rt, "ExpoCrypto: expected Uint8Array");
  }
  auto storage = object.getPropertyAsObject(rt,"buffer").getArrayBuffer(rt);
  auto offset = object.getProperty(rt,"byteOffset");
  auto length = object.getProperty(rt,"byteLength");
  const auto max = static_cast<double>(storage.size(rt));
  auto range = [max](const jsi::Value& x) {
    return x.isNumber() && x.asNumber() >= 0 && x.asNumber() <= max &&
      std::floor(x.asNumber()) == x.asNumber();
  };
  if (!range(offset) || !range(length) || length.asNumber() > max - offset.asNumber()) {
    throw jsi::JSError(rt, "ExpoCrypto: invalid byte view");
  }
  return {std::move(storage),size_t(offset.asNumber()),size_t(length.asNumber())};
}

class ExpoPrimitiveModule final : public rnoh::TurboModule {
 public:
  ExpoPrimitiveModule(Context ctx, std::string name,
                      OwnerCheck isCurrentOwner,
                      PublicInfoReader info)
      : TurboModule(ctx,name), name_(std::move(name)), owner_(ctx.safeInstance),
        isCurrentOwner_(std::move(isCurrentOwner)), information_(std::move(info)) {
    if (name_ != "ExpoCrypto") {
      methodMap_["getConstants"] = {0, getConstants};
      return;
    }
    methodMap_["getRandomValues"] = {1, randomValues};
    methodMap_["randomUUID"] = {0, randomUuid};
    methodMap_["digest"] = {3, digestBytes};
    methodMap_["digestStringAsync"] = {3, digestStringAsync};
  }

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    if (name_ != "ExpoCrypto") {
      const auto key = propName.utf8(rt);
      if (name_ == "ExpoApplication") {
        if (key == "applicationId" || key == "nativeApplicationVersion" ||
            key == "nativeBuildVersion") {
          auto constants = getConstants(rt, *this, nullptr, 0);
          if (constants.isObject()) {
            return constants.asObject(rt).getProperty(rt, propName);
          }
        }
      } else if (name_ == "ExponentConstants") {
        if (key == "sessionId" || key == "executionEnvironment" ||
            key == "manifest" || key == "expoConfig") {
          auto constants = getConstants(rt, *this, nullptr, 0);
          if (constants.isObject()) {
            return constants.asObject(rt).getProperty(rt, propName);
          }
        }
      }
    }
    return rnoh::TurboModule::get(rt, propName);
  }

 private:
  using Base = facebook::react::TurboModule;
  static ExpoPrimitiveModule& owned(jsi::Runtime& rt, Base& base, size_t actual, size_t expected) {
    auto& self = static_cast<ExpoPrimitiveModule&>(base);
    if (actual != expected || !self.owner_.lock() || !self.isCurrentOwner_ ||
        !self.isCurrentOwner_(rt)) {
      throw jsi::JSError(rt,"Expo primitive: no current owner or wrong argument count");
    }
    return self;
  }

  static jsi::Value randomValues(jsi::Runtime& rt, Base& base, const jsi::Value* a, size_t n) {
    owned(rt,base,n,1);
    auto view = byteView(rt,a[0]);
    if (view.length > 65536) throw jsi::JSError(rt,"ExpoCrypto: random byte limit exceeded");
    try {
      std::vector<uint8_t> bytes(view.length);
      fillRandom(bytes.data(),bytes.size());
      if (view.length) std::memcpy(view.bytes(rt),bytes.data(),view.length);
      return jsi::Value::undefined();
    } catch (const std::runtime_error& error) {
      throw jsi::JSError(rt,error.what());
    }
  }

  static jsi::Value randomUuid(jsi::Runtime& rt, Base& base, const jsi::Value*, size_t n) {
    owned(rt,base,n,0);
    try { return jsi::String::createFromUtf8(rt,uuid()); }
    catch (const std::runtime_error& error) { throw jsi::JSError(rt,error.what()); }
  }

  static jsi::Value digestBytes(jsi::Runtime& rt, Base& base, const jsi::Value* a, size_t n) {
    owned(rt,base,n,3);
    if (!a[0].isString()) throw jsi::JSError(rt,"ExpoCrypto: algorithm must be a string");
    auto out = byteView(rt,a[1]), in = byteView(rt,a[2]);
    try {
      const auto bytes = digest(a[0].getString(rt).utf8(rt),in.bytes(rt),in.length);
      if (bytes.size() != out.length) throw std::runtime_error("ExpoCrypto: wrong digest output size");
      std::memcpy(out.bytes(rt),bytes.data(),bytes.size());
      return jsi::Value::undefined();
    } catch (const std::runtime_error& error) {
      throw jsi::JSError(rt,error.what());
    }
  }

  static jsi::Value digestStringAsync(jsi::Runtime& rt, Base& base, const jsi::Value* a, size_t n) {
    owned(rt,base,n,3);
    if (!a[0].isString() || !a[1].isString() || !a[2].isObject()) {
      throw jsi::JSError(rt,"ExpoCrypto: invalid digest string arguments");
    }
    auto encoding = a[2].asObject(rt).getProperty(rt,"encoding");
    if (!encoding.isString()) throw jsi::JSError(rt,"ExpoCrypto: digest encoding required");
    const auto format = encoding.getString(rt).utf8(rt);
    if (format != "hex" && format != "base64") throw jsi::JSError(rt,"ExpoCrypto: unsupported encoding");
    auto input = a[1].getString(rt).utf8(rt);
    try {
      const auto bytes = digest(a[0].getString(rt).utf8(rt),
          reinterpret_cast<uint8_t*>(input.data()),input.size());
      const auto encoded = format == "hex" ? hex(bytes.data(),bytes.size()) : base64(bytes.data(),bytes.size());
      auto promise = rt.global().getPropertyAsObject(rt,"Promise");
      return promise.getPropertyAsFunction(rt,"resolve").callWithThis(
          rt,promise,jsi::String::createFromUtf8(rt,encoded));
    } catch (const std::runtime_error& error) {
      throw jsi::JSError(rt,error.what());
    }
  }

  static jsi::Value getConstants(jsi::Runtime& rt, Base& base, const jsi::Value*, size_t n) {
    auto& self = owned(rt,base,n,0);
    const auto info = self.information_ ? self.information_() : PublicApplicationInfo{};
    if (!info.embedded || info.bundleName != "com.qiuz.t3code.mobile" ||
        info.versionName.empty() || info.versionCode <= 0) {
      throw jsi::JSError(rt, "Expo primitive: no current package metadata");
    }
    jsi::Object result(rt);
    if (self.name_ == "ExpoApplication") {
      result.setProperty(rt,"applicationId",jsi::String::createFromUtf8(rt,info.bundleName));
      result.setProperty(rt,"nativeApplicationVersion",jsi::String::createFromUtf8(rt,info.versionName));
      result.setProperty(rt,"nativeBuildVersion",jsi::String::createFromUtf8(rt,std::to_string(info.versionCode)));
    } else {
      if (self.sessionId_.empty()) {
        try { self.sessionId_ = uuid(); }
        catch (const std::runtime_error& error) { throw jsi::JSError(rt,error.what()); }
      }
      result.setProperty(rt,"sessionId",jsi::String::createFromUtf8(rt,self.sessionId_));
      result.setProperty(rt,"executionEnvironment","standalone");
      auto makeConfig = [&]() {
        jsi::Object cfg(rt);
        cfg.setProperty(rt,"version",jsi::String::createFromUtf8(rt,info.versionName));
        if (info.installedScheme=="t3code") {
          cfg.setProperty(rt,"scheme",jsi::String::createFromUtf8(rt,info.installedScheme));
        }
        return cfg;
      };
      result.setProperty(rt,"manifest",makeConfig());
      result.setProperty(rt,"expoConfig",makeConfig());
    }
    return result;
  }

  std::string name_;
  rnoh::RNInstance::SafeWeak owner_;
  OwnerCheck isCurrentOwner_;
  PublicInfoReader information_;
  std::string sessionId_;
};

inline std::shared_ptr<rnoh::TurboModule> tryMakeExpoPrimitive(
    rnoh::TurboModule::Context context, const std::string& name,
    const OwnerCheck& isCurrentOwner,
    const PublicInfoReader& application) {
  if (name != "ExpoCrypto" && name != "ExponentConstants" && name != "ExpoApplication") return nullptr;
  if (!isCurrentOwner || !context.safeInstance.lock()) return nullptr;
  if (name != "ExpoCrypto" && !application) return nullptr;
  return std::make_shared<ExpoPrimitiveModule>(context,name,isCurrentOwner,application);
}

} // namespace mobile_expo
} // namespace t3::harmony::original
