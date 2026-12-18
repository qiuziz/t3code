#include "OriginalExpoGlassAndVoice088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <utility>

namespace t3::harmony::original {
namespace {

constexpr auto kGlassModuleName = "ExpoGlassEffect";
constexpr auto kVoiceModuleName = "T3VoiceTranscription";

class OriginalExpoGlassEffectModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoGlassEffectModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(getConstants, 0),
    };
  }
};

class OriginalT3VoiceTranscriptionModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalT3VoiceTranscriptionModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(isAppleSpeechAvailable, 0),
        ARK_ASYNC_METHOD_METADATA(prepareAppleSpeech, 1),
        ARK_ASYNC_METHOD_METADATA(transcribeWithAppleSpeech, 2),
        ARK_ASYNC_METHOD_METADATA(decodeRecording, 1),
    };
  }
};

class OriginalExpoGlassAndVoiceFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (!context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    if (name == kGlassModuleName) {
      return std::make_shared<OriginalExpoGlassEffectModule>(std::move(context), name);
    }
    if (name == kVoiceModuleName) {
      return std::make_shared<OriginalT3VoiceTranscriptionModule>(std::move(context), name);
    }
    return nullptr;
  }
};

class OriginalExpoGlassAndVoicePackage final : public rnoh::Package {
 public:
  explicit OriginalExpoGlassAndVoicePackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoGlassAndVoiceFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoGlassAndVoice088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoGlassAndVoicePackage>(std::move(context));
}

} // namespace t3::harmony::original
