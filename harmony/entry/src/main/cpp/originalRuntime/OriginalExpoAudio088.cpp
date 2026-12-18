#include "OriginalExpoAudio088.h"
#include "RNOH/ArkTSTurboModule.h"
#include "RNOH/TaskExecutor/TaskExecutor.h"
#include <jsi/jsi.h>
#include <memory>
#include <string>
#include <utility>

namespace t3::harmony::original {
namespace {

using namespace facebook;

constexpr auto kModuleName = "ExpoAudio";

// Injects genuine JS classes AudioPlayer & AudioRecorder backed by ExpoAudio ArkTS TurboModule methods.
const char* kAudioClassesBootstrapJs = R"JS(
(function(nativeMod) {
  if (nativeMod.__t3AudioClasses) return nativeMod.__t3AudioClasses;
  let nextId = 1;
  function makeEmitterBase() {
    this._listeners = {};
  }
  makeEmitterBase.prototype.addListener = function(eventName, listener) {
    if (!this._listeners[eventName]) this._listeners[eventName] = [];
    this._listeners[eventName].push(listener);
    const self = this;
    return {
      remove: function() {
        const list = self._listeners[eventName];
        if (!list) return;
        const idx = list.indexOf(listener);
        if (idx >= 0) list.splice(idx, 1);
      }
    };
  };
  makeEmitterBase.prototype.removeAllListeners = function(eventName) {
    if (eventName) delete this._listeners[eventName];
    else this._listeners = {};
  };
  makeEmitterBase.prototype.emit = function(eventName, payload) {
    const list = this._listeners[eventName];
    if (!list) return;
    for (let i = 0; i < list.length; i++) {
      try { list[i](payload); } catch (_) {}
    }
  };

  function AudioPlayer(source, updateInterval, keepAudioSessionActive) {
    makeEmitterBase.call(this);
    this.id = "player_" + (nextId++);
    this.playing = false;
    this.paused = true;
    this.isLoaded = false;
    this.isBuffering = false;
    this.loop = false;
    this.muted = false;
    this.volume = 1.0;
    this.playbackRate = 1.0;
    this.currentTime = 0;
    this.duration = 0;
    this.currentStatus = {
      id: this.id,
      playing: false,
      isLoaded: false,
      isBuffering: false,
      currentTime: 0,
      duration: 0,
      loop: false,
      mute: false,
      playbackRate: 1.0,
      didJustFinish: false,
      timeControlStatus: "paused",
      reasonForWaitingToPlay: ""
    };
    const uri = source && typeof source === "object" ? (source.uri || "") : (typeof source === "string" ? source : "");
    if (uri) {
      nativeMod.playerCreateAsync(this.id, uri).catch(function() {});
    }
  }
  AudioPlayer.prototype = Object.create(makeEmitterBase.prototype);
  AudioPlayer.prototype.constructor = AudioPlayer;
  AudioPlayer.prototype.play = function() {
    this.playing = true;
    this.paused = false;
    nativeMod.playerPlayAsync(this.id).catch(function() {});
  };
  AudioPlayer.prototype.pause = function() {
    this.playing = false;
    this.paused = true;
    nativeMod.playerPauseAsync(this.id).catch(function() {});
  };
  AudioPlayer.prototype.replace = function(source) {
    const uri = source && typeof source === "object" ? (source.uri || "") : (typeof source === "string" ? source : "");
    nativeMod.playerReplaceAsync(this.id, uri).catch(function() {});
  };
  AudioPlayer.prototype.seekTo = function(seconds) {
    this.currentTime = Number(seconds) || 0;
    return nativeMod.playerSeekAsync(this.id, this.currentTime);
  };
  AudioPlayer.prototype.setPlaybackRate = function(rate) {
    this.playbackRate = Number(rate) || 1.0;
    nativeMod.playerSetRateAsync(this.id, this.playbackRate).catch(function() {});
  };
  AudioPlayer.prototype.setAudioSamplingEnabled = function() {};
  AudioPlayer.prototype.remove = function() {
    this.release();
  };
  AudioPlayer.prototype.release = function() {
    this.playing = false;
    this.removeAllListeners();
    nativeMod.playerReleaseAsync(this.id).catch(function() {});
  };

  function AudioRecorder(options) {
    makeEmitterBase.call(this);
    this.id = "recorder_" + (nextId++);
    this.isRecording = false;
    this.uri = null;
    this.currentTime = 0;
    this._options = options || {};
  }
  AudioRecorder.prototype = Object.create(makeEmitterBase.prototype);
  AudioRecorder.prototype.constructor = AudioRecorder;
  AudioRecorder.prototype.prepareToRecordAsync = function(options) {
    this._options = options || this._options;
    const self = this;
    return nativeMod.recorderPrepareAsync(this.id).then(function(uri) {
      self.uri = uri || null;
      return { canRecord: true, isRecording: false, durationMillis: 0, url: self.uri };
    });
  };
  AudioRecorder.prototype.record = function() {
    this.isRecording = true;
    nativeMod.recorderStartAsync(this.id).catch(function() {});
  };
  AudioRecorder.prototype.recordForDuration = function() {
    this.record();
  };
  AudioRecorder.prototype.pause = function() {
    this.isRecording = false;
    nativeMod.recorderPauseAsync(this.id).catch(function() {});
  };
  AudioRecorder.prototype.stop = function() {
    this.isRecording = false;
    const self = this;
    return nativeMod.recorderStopAsync(this.id).then(function(uri) {
      if (uri) self.uri = uri;
      return { isRecording: false, url: self.uri, durationMillis: self.currentTime * 1000 };
    });
  };
  AudioRecorder.prototype.getStatus = function() {
    return {
      canRecord: true,
      isRecording: this.isRecording,
      durationMillis: this.currentTime * 1000,
      mediaServicesDidReset: false,
      url: this.uri
    };
  };
  AudioRecorder.prototype.getAvailableInputs = function() {
    return Promise.resolve([]);
  };
  AudioRecorder.prototype.getCurrentInput = function() {
    return Promise.resolve(null);
  };
  AudioRecorder.prototype.setInput = function() {};
  AudioRecorder.prototype.release = function() {
    this.isRecording = false;
    this.removeAllListeners();
    nativeMod.recorderReleaseAsync(this.id).catch(function() {});
  };

  function AudioPlaylist() { makeEmitterBase.call(this); }
  AudioPlaylist.prototype = Object.create(makeEmitterBase.prototype);
  AudioPlaylist.prototype.constructor = AudioPlaylist;
  AudioPlaylist.prototype.release = function() { this.removeAllListeners(); };

  function AudioStream() { makeEmitterBase.call(this); }
  AudioStream.prototype = Object.create(makeEmitterBase.prototype);
  AudioStream.prototype.constructor = AudioStream;
  AudioStream.prototype.release = function() { this.removeAllListeners(); };

  nativeMod.__t3AudioClasses = {
    AudioPlayer: AudioPlayer,
    AudioRecorder: AudioRecorder,
    AudioPlaylist: AudioPlaylist,
    AudioStream: AudioStream
  };
  return nativeMod.__t3AudioClasses;
})
)JS";

class OriginalExpoAudioModule final : public rnoh::ArkTSTurboModule {
 public:
  OriginalExpoAudioModule(Context context, const std::string& name)
      : ArkTSTurboModule(std::move(context), name) {
    methodMap_ = {
        ARK_METHOD_METADATA(setAudioSessionOwner, 1),
        ARK_ASYNC_METHOD_METADATA(setIsAudioActiveAsync, 1),
        ARK_ASYNC_METHOD_METADATA(setAudioModeAsync, 1),
        ARK_ASYNC_METHOD_METADATA(getRecordingPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(requestRecordingPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(requestNotificationPermissionsAsync, 0),
        ARK_ASYNC_METHOD_METADATA(preload, 2),
        ARK_ASYNC_METHOD_METADATA(clearPreloadedSource, 1),
        ARK_ASYNC_METHOD_METADATA(clearAllPreloadedSources, 0),
        ARK_ASYNC_METHOD_METADATA(getPreloadedSources, 0),
        ARK_ASYNC_METHOD_METADATA(playerCreateAsync, 2),
        ARK_ASYNC_METHOD_METADATA(playerPlayAsync, 1),
        ARK_ASYNC_METHOD_METADATA(playerPauseAsync, 1),
        ARK_ASYNC_METHOD_METADATA(playerReplaceAsync, 2),
        ARK_ASYNC_METHOD_METADATA(playerSeekAsync, 2),
        ARK_ASYNC_METHOD_METADATA(playerSetRateAsync, 2),
        ARK_ASYNC_METHOD_METADATA(playerReleaseAsync, 1),
        ARK_ASYNC_METHOD_METADATA(recorderPrepareAsync, 1),
        ARK_ASYNC_METHOD_METADATA(recorderStartAsync, 1),
        ARK_ASYNC_METHOD_METADATA(recorderPauseAsync, 1),
        ARK_ASYNC_METHOD_METADATA(recorderStopAsync, 1),
        ARK_ASYNC_METHOD_METADATA(recorderReleaseAsync, 1),
    };
  }

  jsi::Value get(jsi::Runtime& rt, const jsi::PropNameID& propName) override {
    const std::string key = propName.utf8(rt);
    if (key == "AudioPlayer" || key == "AudioRecorder" || key == "AudioPlaylist" || key == "AudioStream") {
      if (!classesCache_ || classesRuntime_ != &rt) {
        jsi::Object bridge(rt);
        for (const char* methodName : {
                 "playerCreateAsync",
                 "playerPlayAsync",
                 "playerPauseAsync",
                 "playerReplaceAsync",
                 "playerSeekAsync",
                 "playerSetRateAsync",
                 "playerReleaseAsync",
                 "recorderPrepareAsync",
                 "recorderStartAsync",
                 "recorderPauseAsync",
                 "recorderStopAsync",
                 "recorderReleaseAsync",
             }) {
          bridge.setProperty(
              rt,
              methodName,
              ArkTSTurboModule::get(rt, jsi::PropNameID::forAscii(rt, methodName)));
        }
        auto factoryFn = rt.evaluateJavaScript(
            std::make_shared<jsi::StringBuffer>(kAudioClassesBootstrapJs),
            "OriginalExpoAudio088.js").asObject(rt).asFunction(rt);
        classesCache_ = std::make_shared<jsi::Object>(factoryFn.call(rt, bridge).asObject(rt));
        classesRuntime_ = &rt;
      }
      return classesCache_->getProperty(rt, key.c_str());
    }
    return ArkTSTurboModule::get(rt, propName);
  }

 private:
  jsi::Runtime* classesRuntime_ = nullptr;
  std::shared_ptr<jsi::Object> classesCache_;
};

class OriginalExpoAudioFactory final : public rnoh::TurboModuleFactoryDelegate {
 public:
  SharedTurboModule createTurboModule(Context context, const std::string& name) const override {
    if (name != kModuleName || !context.taskExecutor ||
        !context.taskExecutor->isOnTaskThread(rnoh::TaskThread::JS) ||
        !context.safeInstance.lock() || !context.arkTSTurboModuleInstanceRef ||
        context.turboModuleThread != rnoh::TaskThread::MAIN) {
      return nullptr;
    }
    return std::make_shared<OriginalExpoAudioModule>(std::move(context), name);
  }
};

class OriginalExpoAudioPackage final : public rnoh::Package {
 public:
  explicit OriginalExpoAudioPackage(Context context) : Package(std::move(context)) {}
  std::unique_ptr<rnoh::TurboModuleFactoryDelegate> createTurboModuleFactoryDelegate() override {
    return std::make_unique<OriginalExpoAudioFactory>();
  }
};

} // namespace

rnoh::Package::Shared makeOriginalExpoAudio088Package(rnoh::Package::Context context) {
  return std::make_shared<OriginalExpoAudioPackage>(std::move(context));
}

} // namespace t3::harmony::original
