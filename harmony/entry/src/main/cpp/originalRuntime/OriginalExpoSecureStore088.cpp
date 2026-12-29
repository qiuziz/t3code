#include "OriginalExpoSecureStore088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <huks/native_huks_api.h>
#include <hilog/log.h>
#include <huks/native_huks_param.h>
#include <algorithm>
#include <mutex>
#include <string_view>
#include <string>
#include <sys/random.h>
#include <utility>
#include <vector>

namespace t3::harmony::original {
namespace {

constexpr auto kModuleName = "ExpoSecureStore";
using Bytes = std::vector<uint8_t>;

const std::string kPrefix = "__t3_huks_v1__:";
const std::string kEmptyPrefix = "__t3_huks_empty_v1__:";
const std::string kEmptyMarker = "t3-empty-value";

OH_Huks_Blob blob(const std::string& s) {
  return {static_cast<uint32_t>(s.size()), reinterpret_cast<uint8_t*>(const_cast<char*>(s.data()))};
}

OH_Huks_Blob blob(Bytes& b) {
  return {static_cast<uint32_t>(b.size()), b.data()};
}

const char kB64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

std::string encode64(const Bytes& in) {
  std::string out;
  for (size_t i = 0; i < in.size(); i += 3) {
    uint32_t n = static_cast<uint32_t>(in[i]) << 16;
    if (i + 1 < in.size()) n |= static_cast<uint32_t>(in[i + 1]) << 8;
    if (i + 2 < in.size()) n |= static_cast<uint32_t>(in[i + 2]);
    out.push_back(kB64[(n >> 18) & 63]);
    out.push_back(kB64[(n >> 12) & 63]);
    out.push_back(i + 1 < in.size() ? kB64[(n >> 6) & 63] : '=');
    out.push_back(i + 2 < in.size() ? kB64[n & 63] : '=');
  }
  return out;
}

bool decode64(const std::string& in, Bytes& out) {
  if (in.empty() || in.size() % 4 != 0) return false;
  uint32_t buf = 0;
  int bits = 0;
  for (size_t i = 0; i < in.size(); ++i) {
    char c = in[i];
    if (c == '=') {
      return i + 2 >= in.size() && (i + 1 == in.size() || in[i + 1] == '=');
    }
    const char* p = c == '\0' ? nullptr : std::char_traits<char>::find(kB64, 64, c);
    if (!p) return false;
    buf = (buf << 6) | static_cast<uint32_t>(p - kB64);
    bits += 6;
    if (bits >= 8) {
      bits -= 8;
      out.push_back(static_cast<uint8_t>((buf >> bits) & 0xff));
    }
  }
  return true;
}

struct Params {
  OH_Huks_ParamSet* set = nullptr;
  ~Params() {
    if (set) OH_Huks_FreeParamSet(&set);
  }
  bool build(const std::vector<OH_Huks_Param>& params) {
    if (OH_Huks_InitParamSet(&set).errorCode != OH_HUKS_SUCCESS) return false;
    if (!params.empty() && OH_Huks_AddParams(set, params.data(), params.size()).errorCode != OH_HUKS_SUCCESS) return false;
    return OH_Huks_BuildParamSet(&set).errorCode == OH_HUKS_SUCCESS;
  }
};

OH_Huks_Param uintParam(uint32_t tag, uint32_t value) {
  OH_Huks_Param p{};
  p.tag = tag;
  p.uint32Param = value;
  return p;
}

OH_Huks_Param blobParam(uint32_t tag, const uint8_t* data, size_t size) {
  OH_Huks_Param p{};
  p.tag = tag;
  p.blob = {static_cast<uint32_t>(size), const_cast<uint8_t*>(data)};
  return p;
}

std::mutex& cryptoMutex() {
  static std::mutex m;
  return m;
}

bool ensureKey(bool create) {
  const std::string aliasText = "com.qiuz.t3code.securestore.aes256";
  OH_Huks_Blob alias = blob(aliasText);
  Params empty;
  if (!empty.build({})) return false;
  auto existing = OH_Huks_IsKeyItemExist(&alias, empty.set);
  if (existing.errorCode == OH_HUKS_SUCCESS) return true;
  if (!create || existing.errorCode != OH_HUKS_ERR_CODE_ITEM_NOT_EXIST) return false;
  Params gen;
  if (!gen.build({
      uintParam(OH_HUKS_TAG_ALGORITHM, OH_HUKS_ALG_AES),
      uintParam(OH_HUKS_TAG_KEY_SIZE, OH_HUKS_AES_KEY_SIZE_256),
      uintParam(OH_HUKS_TAG_PURPOSE, OH_HUKS_KEY_PURPOSE_ENCRYPT | OH_HUKS_KEY_PURPOSE_DECRYPT),
      uintParam(OH_HUKS_TAG_BLOCK_MODE, OH_HUKS_MODE_GCM),
      uintParam(OH_HUKS_TAG_PADDING, OH_HUKS_PADDING_NONE),
  })) return false;
  return OH_Huks_GenerateKeyItem(&alias, gen.set, nullptr).errorCode == OH_HUKS_SUCCESS;
}

bool crypt(bool encrypt, Bytes& iv, const Bytes& input, Bytes& tag, Bytes& output) {
  uint8_t aad[] = {'t', '3', 's', 's', 'v', '1'};
  std::vector<OH_Huks_Param> list = {
      uintParam(OH_HUKS_TAG_ALGORITHM, OH_HUKS_ALG_AES),
      uintParam(OH_HUKS_TAG_KEY_SIZE, OH_HUKS_AES_KEY_SIZE_256),
      uintParam(OH_HUKS_TAG_PURPOSE, encrypt ? OH_HUKS_KEY_PURPOSE_ENCRYPT : OH_HUKS_KEY_PURPOSE_DECRYPT),
      uintParam(OH_HUKS_TAG_BLOCK_MODE, OH_HUKS_MODE_GCM),
      uintParam(OH_HUKS_TAG_PADDING, OH_HUKS_PADDING_NONE),
      blobParam(OH_HUKS_TAG_NONCE, iv.data(), iv.size()),
      blobParam(OH_HUKS_TAG_ASSOCIATED_DATA, aad, sizeof(aad)),
  };
  if (!encrypt) list.push_back(blobParam(OH_HUKS_TAG_AE_TAG, tag.data(), tag.size()));
  Params params;
  if (!params.build(list)) return false;

  const std::string aliasText = "com.qiuz.t3code.securestore.aes256";
  OH_Huks_Blob alias = blob(aliasText);
  Bytes handleBytes(256);
  OH_Huks_Blob handle = blob(handleBytes);
  if (OH_Huks_InitSession(&alias, params.set, &handle, nullptr).errorCode != OH_HUKS_SUCCESS) return false;

  Bytes inCopy = input;
  OH_Huks_Blob in = blob(inCopy);
  output.resize(input.size() + 1024);
  OH_Huks_Blob out = blob(output);
  auto result = OH_Huks_FinishSession(&handle, params.set, &in, &out);
  std::fill(inCopy.begin(), inCopy.end(), 0);
  if (result.errorCode != OH_HUKS_SUCCESS || out.size > output.size()) {
    OH_Huks_AbortSession(&handle, params.set);
    return false;
  }
  output.resize(out.size);
  return true;
}

bool startsWith(const std::string& s, const std::string& prefix) {
  return s.compare(0, prefix.size(), prefix) == 0;
}

bool encryptSync(const std::string& plaintext, std::string& encoded) {
  std::lock_guard<std::mutex> lock(cryptoMutex());
  if (!ensureKey(true)) return false;
  Bytes iv(12);
  size_t got = 0;
  while (got < iv.size()) {
    ssize_t n = getrandom(iv.data() + got, iv.size() - got, 0);
    if (n <= 0) return false;
    got += static_cast<size_t>(n);
  }
  const std::string& source = plaintext.empty() ? kEmptyMarker : plaintext;
  Bytes input(source.begin(), source.end());
  Bytes tag;
  Bytes output;
  bool ok = crypt(true, iv, input, tag, output);
  std::fill(input.begin(), input.end(), 0);
  if (!ok || output.size() <= 16) return false;
  encoded = (plaintext.empty() ? kEmptyPrefix : kPrefix) + encode64(iv) + ":" + encode64(output);
  return true;
}

bool decryptSync(const std::string& encoded, std::string& plaintext) {
  std::lock_guard<std::mutex> lock(cryptoMutex());
  bool empty = startsWith(encoded, kEmptyPrefix);
  if (!empty && !startsWith(encoded, kPrefix)) return false;
  std::string rest = encoded.substr((empty ? kEmptyPrefix : kPrefix).size());
  size_t sep = rest.find(':');
  if (sep == std::string::npos || sep == 0) return false;
  Bytes iv;
  Bytes full;
  if (!decode64(rest.substr(0, sep), iv) || iv.size() != 12) return false;
  if (!decode64(rest.substr(sep + 1), full) || full.size() <= 16) return false;
  if (!ensureKey(false)) return false;
  Bytes cipher(full.begin(), full.end() - 16);
  Bytes tag(full.end() - 16, full.end());
  Bytes output;
  if (!crypt(false, iv, cipher, tag, output)) return false;
  plaintext.assign(output.begin(), output.end());
  std::fill(output.begin(), output.end(), 0);
  if (empty) {
    if (plaintext != kEmptyMarker) return false;
    plaintext.clear();
  }
  return true;
}

namespace jsi = facebook::jsi;

jsi::Value js(jsi::Runtime& rt, const std::string& s) {
  return jsi::Value(jsi::String::createFromUtf8(rt, s));
}

std::string text(jsi::Runtime& rt, const jsi::Value& v) {
  return v.getString(rt).utf8(rt);
}

class OriginalExpoSecureStoreModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoSecureStoreModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        {"getConstants", {0, getConstantsChecked}},
        {"getValueWithKeyAsync", {2, getAsyncChecked}},
        ARK_ASYNC_METHOD_METADATA(setValueWithKeyAsync, 3),
        ARK_ASYNC_METHOD_METADATA(deleteValueWithKeyAsync, 2),
        {"getValueWithKeySync", {2, getSyncChecked}},
        {"setValueWithKeySync", {3, setSync}},
        ARK_METHOD_METADATA(canUseBiometricAuthentication, 0),
    };
  }

 private:
  // Read-only startup check: verify that the synchronous HUKS NDK path can decrypt the records
  // written by earlier versions and round-trip new values. Logs counts only, never secrets.
  static jsi::Value getSyncChecked(jsi::Runtime& rt, facebook::react::TurboModule& tm,
                                   const jsi::Value* args, size_t count) {
    runNativeCheck(rt, tm);
    return getSync(rt, tm, args, count);
  }
  static jsi::Value getAsyncChecked(jsi::Runtime& rt, facebook::react::TurboModule& tm,
                                    const jsi::Value* args, size_t count) {
    runNativeCheck(rt, tm);
    return static_cast<OriginalExpoSecureStoreModule&>(tm).callAsync(rt, "getValueWithKeyAsync", args, count);
  }

  static void runNativeCheck(jsi::Runtime& rt, facebook::react::TurboModule& tm) {
    auto& self = static_cast<OriginalExpoSecureStoreModule&>(tm);
    static std::once_flag once;
    std::call_once(once, [&]() {
      try {
        int total = 0, matched = 0;
        jsi::Value data = self.call(rt, "secureStoreCheckDataBridge", nullptr, 0);
        if (data.isString()) {
          std::string all = text(rt, data);
          size_t pos = 0;
          while (pos < all.size()) {
            size_t end = all.find('\n', pos);
            if (end == std::string::npos) end = all.size();
            std::string encoded = all.substr(pos, end - pos);
            pos = end + 1;
            if (encoded.empty()) continue;
            total++;
            std::string plain;
            if (decryptSync(encoded, plain)) {
              std::vector<jsi::Value> cmp;
              cmp.emplace_back(js(rt, encoded));
              cmp.emplace_back(js(rt, plain));
              jsi::Value ok = self.call(rt, "secureStoreCheckCompareBridge", cmp.data(), cmp.size());
              if (ok.isString() && text(rt, ok) == "1") matched++;
            }
            std::fill(plain.begin(), plain.end(), '\0');
          }
        }
        std::string enc, dec, emptyEnc, emptyDec;
        bool roundtrip = encryptSync("t3-self-check", enc) && decryptSync(enc, dec) && dec == "t3-self-check" &&
                         encryptSync("", emptyEnc) && decryptSync(emptyEnc, emptyDec) && emptyDec.empty();
        OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "T3SecureStore",
                     "sync native check stored=%{public}d matched=%{public}d roundtrip=%{public}d",
                     total, matched, roundtrip ? 1 : 0);
      } catch (...) {
        OH_LOG_Print(LOG_APP, LOG_WARN, 0x0000, "T3SecureStore", "sync native check failed");
      }
    });
  }
  static jsi::Value getConstantsChecked(jsi::Runtime& rt, facebook::react::TurboModule& tm,
                                        const jsi::Value* args, size_t count) {
    runNativeCheck(rt, tm);
    return static_cast<OriginalExpoSecureStoreModule&>(tm).call(rt, "getConstants", args, count);
  }

  // HUKS NDK calls complete synchronously, so a cache miss (prewarm timed out or failed)
  // still blocks until the stored value is decrypted, matching iOS Keychain reads.
  static jsi::Value getSync(jsi::Runtime& rt, facebook::react::TurboModule& tm,
                            const jsi::Value* args, size_t count) {
    auto& self = static_cast<OriginalExpoSecureStoreModule&>(tm);
    jsi::Value state = self.call(rt, "readSecureStoreSyncBridge", args, count);
    if (!state.isString()) throw jsi::JSError(rt, "SecureStore returned an invalid read state");
    std::string s = text(rt, state);
    if (s.empty()) throw jsi::JSError(rt, "SecureStore returned an empty read state");
    if (s[0] == 'm') return jsi::Value::null();
    if (s[0] == 'v') return js(rt, s.substr(1));
    if (s[0] != 'p') throw jsi::JSError(rt, "SecureStore returned an unknown read state");

    size_t sep = s.find(':', 1);
    if (sep == std::string::npos || count < 1) throw jsi::JSError(rt, "SecureStore pending read is malformed");
    std::string version = s.substr(1, sep - 1);
    std::string encoded = s.substr(sep + 1);
    std::string plain;
    if (!decryptSync(encoded, plain)) {
      throw jsi::JSError(rt, "SecureStore value exists but could not be decrypted");
    }
    jsi::Value options = count > 1 ? jsi::Value(rt, args[1]) : jsi::Value::undefined();
    std::vector<jsi::Value> commit;
    commit.emplace_back(rt, args[0]);
    commit.emplace_back(std::move(options));
    commit.emplace_back(js(rt, version));
    commit.emplace_back(js(rt, encoded));
    commit.emplace_back(js(rt, plain));
    jsi::Value current = self.call(rt, "completeSecureStoreSyncReadBridge", commit.data(), commit.size());
    std::fill(plain.begin(), plain.end(), '\0');
    if (!current.isString()) throw jsi::JSError(rt, "SecureStore returned an invalid read result");
    std::string c = text(rt, current);
    if (c == "m") return jsi::Value::null();
    if (c.empty() || c[0] != 'v') throw jsi::JSError(rt, "SecureStore value changed while reading; retry the read");
    return js(rt, c.substr(1));
  }

  static jsi::Value setSync(jsi::Runtime& rt, facebook::react::TurboModule& tm,
                            const jsi::Value* args, size_t count) {
    auto& self = static_cast<OriginalExpoSecureStoreModule&>(tm);
    if (count < 2 || !args[1].isString()) throw jsi::JSError(rt, "Invalid SecureStore key");
    std::string value;
    if (args[0].isString()) {
      value = text(rt, args[0]);
    } else {
      value = args[0].toString(rt).utf8(rt);
    }
    std::string encrypted;
    bool ok = encryptSync(value, encrypted);
    std::fill(value.begin(), value.end(), '\0');
    if (!ok) throw jsi::JSError(rt, "SecureStore encryption failed; nothing was written");
    std::vector<jsi::Value> write;
    write.emplace_back(js(rt, encrypted));
    write.emplace_back(rt, args[1]);
    write.emplace_back(count > 2 ? jsi::Value(rt, args[2]) : jsi::Value::undefined());
    write.emplace_back(js(rt, args[0].isString() ? text(rt, args[0]) : args[0].toString(rt).utf8(rt)));
    return self.call(rt, "writeSecureStoreSyncBridge", write.data(), write.size());
  }
};

class OriginalExpoSecureStoreFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoSecureStoreModule>(std::move(context), name);
  }
};

class OriginalExpoSecureStorePackage final : public rnoh::Package {
 public:
  explicit OriginalExpoSecureStorePackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoSecureStoreFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoSecureStore088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoSecureStorePackage>(std::move(context));
}

} // namespace t3::harmony::original
