const React = require("react");
const { Pressable, View } = require("react-native");

function cn() {
  var out = [];
  for (var i = 0; i < arguments.length; i++) {
    var a = arguments[i];
    if (typeof a === "string" && a.length > 0) out.push(a);
  }
  return out.join(" ");
}

const DEFAULT_RETENTION = { top: 24, bottom: 24, left: 24, right: 24 };

function RowPressable(props) {
  var children = props.children;
  var className = props.className;
  var interactionClassName = props.interactionClassName !== undefined ? props.interactionClassName : "bg-row-hover";
  var interactionOpacity = props.interactionOpacity !== undefined ? props.interactionOpacity : 1;
  var rest = {};
  for (var k in props) {
    if (k !== "children" && k !== "className" && k !== "interactionClassName" && k !== "interactionOpacity") {
      rest[k] = props[k];
    }
  }
  if (!rest.pressRetentionOffset) {
    rest.pressRetentionOffset = DEFAULT_RETENTION;
  }
  return React.createElement(
    Pressable,
    Object.assign({}, rest, { className: cn("relative overflow-hidden", className) }),
    function (state) {
      var pressed = Boolean(state && state.pressed);
      return React.createElement(
        React.Fragment,
        null,
        React.createElement(View, {
          pointerEvents: "none",
          className: cn("absolute inset-0", interactionClassName),
          style: { opacity: rest.disabled || !pressed ? 0 : interactionOpacity },
        }),
        children
      );
    }
  );
}

module.exports = { RowPressable: RowPressable };
