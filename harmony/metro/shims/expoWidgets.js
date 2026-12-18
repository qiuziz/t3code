"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
function noop() {}
function noopSub() { return { remove: noop }; }
class Widget {
  reload() {}
  updateTimeline() {}
  updateSnapshot() {}
  async getTimeline() { return []; }
  setConfigurationParameterEnum() {}
}
class LiveActivity {
  getId() { return ""; }
  update() {}
  end() {}
  getPushToken() { return null; }
  addPushTokenListener() { return noopSub(); }
}
class LiveActivityFactory {
  start() { return new LiveActivity(); }
  getInstances() { return []; }
  dismissEnded() {}
}
exports.Widget = Widget;
exports.LiveActivity = LiveActivity;
exports.LiveActivityFactory = LiveActivityFactory;
exports.after = function after(date) { return { after: date }; };
exports.createWidget = function createWidget() { return new Widget(); };
exports.createLiveActivity = function createLiveActivity() { return new LiveActivityFactory(); };
exports.addUserInteractionListener = function addUserInteractionListener() { return noopSub(); };
exports.addPushToStartTokenListener = function addPushToStartTokenListener() { return noopSub(); };
exports.widgetsDirectory = "";
exports.registerCustomNotification = noop;
exports.scheduleCustomNotificationAsync = async function () { return ""; };
