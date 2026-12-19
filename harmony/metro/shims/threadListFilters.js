"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var _rn = require("react-native");
var _chip = require("../../../apps/mobile/src/components/ui/Chip.tsx");
var _symbol = require("../../../apps/mobile/src/components/ui/AppSymbol.tsx");
var _prefs = require("../../../apps/mobile/src/features/settings/appearance/AppearancePreferencesProvider.tsx");

// Home "All environments" / "All projects" capsules are wrapped in @react-native-menu/menu
// MenuView, whose Harmony bridge (OriginalMenuView, bindMenu on an RN-hosted Stack) does not
// open on tap on device (0.2.11 QA: both capsules dead). Render the same Chip triggers and
// show the choices inline below the capsule row, using plain Pressables only.
function FilterCapsule(props) {
  var appearance = _prefs.useAppearancePreferences();
  return React.createElement(
    _rn.Pressable,
    {
      accessibilityRole: "button",
      accessibilityLabel: props.accessibilityLabel,
      accessibilityState: { selected: Boolean(props.active), expanded: Boolean(props.expanded) },
      hitSlop: 6,
      onPress: props.onPress
    },
    React.createElement(_chip.Chip, {
      label: props.label,
      selected: props.active || props.expanded,
      trailingIcon: "chevron.down",
      glass: true,
      colorScheme: appearance.themeAppearance
    })
  );
}

function ThreadListFilters(props) {
  var openState = React.useState(null);
  var open = openState[0];
  var setOpen = openState[1];
  var scheme = _rn.Appearance && typeof _rn.Appearance.getColorScheme === "function"
    ? _rn.Appearance.getColorScheme()
    : "light";
  var isDark = scheme === "dark";

  var selectedEnvironment = props.environments.find(function (environment) {
    return environment.environmentId === props.selectedEnvironmentId;
  });
  var selectedProject = props.projects.find(function (project) {
    return project.key === props.selectedProjectKey;
  });

  var envActions = [{ id: "all", title: "All environments", on: props.selectedEnvironmentId === null }].concat(
    props.environments.map(function (environment) {
      return {
        id: JSON.stringify(environment.environmentId),
        title: environment.label,
        on: environment.environmentId === props.selectedEnvironmentId
      };
    })
  );
  var projectActions = [{ id: "all", title: "All projects", on: props.selectedProjectKey === null }].concat(
    props.projects.map(function (project) {
      return { id: JSON.stringify(project.key), title: project.label, on: project.key === props.selectedProjectKey };
    })
  );

  var choose = function (id) {
    if (open === "environment") {
      if (id === "all") props.onEnvironmentChange(null);
      else {
        var environment = props.environments.find(function (candidate) {
          return JSON.stringify(candidate.environmentId) === id;
        });
        if (environment) props.onEnvironmentChange(environment.environmentId);
      }
    } else if (open === "project") {
      if (id === "all") props.onProjectChange(null);
      else {
        var project = props.projects.find(function (candidate) {
          return JSON.stringify(candidate.key) === id;
        });
        if (project) props.onProjectChange(project.key);
      }
    }
    setOpen(null);
  };

  var filtered = props.selectedEnvironmentId !== null || props.selectedProjectKey !== null;
  var textColor = isDark ? "#F5F5F7" : "#171717";
  var mutedColor = isDark ? "rgba(235,235,245,0.6)" : "rgba(60,60,67,0.6)";
  var panelBg = isDark ? "#1C1C1E" : "#FFFFFF";
  var borderColor = isDark ? "rgba(255,255,255,0.12)" : "rgba(60,60,67,0.14)";

  var panel = null;
  if (open !== null) {
    var actions = open === "environment" ? envActions : projectActions;
    panel = React.createElement(
      _rn.View,
      {
        key: "__t3_harmony_filter_panel",
        style: {
          marginHorizontal: props.gutter ? 0 : 0,
          marginBottom: 8,
          borderRadius: 14,
          borderWidth: _rn.StyleSheet.hairlineWidth || 0.5,
          borderColor: borderColor,
          backgroundColor: panelBg,
          overflow: "hidden"
        }
      },
      actions.map(function (action, index) {
        return React.createElement(
          _rn.Pressable,
          {
            key: open + ":" + action.id,
            accessibilityRole: "menuitem",
            accessibilityState: { selected: action.on },
            onPress: function () { choose(action.id); },
            style: {
              minHeight: 44,
              paddingHorizontal: 16,
              flexDirection: "row",
              alignItems: "center",
              borderTopWidth: index === 0 ? 0 : (_rn.StyleSheet.hairlineWidth || 0.5),
              borderTopColor: borderColor
            }
          },
          React.createElement(
            _rn.Text,
            { style: { width: 22, fontSize: 15, color: "#D9468F" } },
            action.on ? "✓" : ""
          ),
          React.createElement(
            _rn.Text,
            { numberOfLines: 1, style: { flex: 1, fontSize: 15, color: action.on ? textColor : mutedColor } },
            action.title
          )
        );
      })
    );
  }

  return React.createElement(
    _rn.View,
    null,
    React.createElement(
      _rn.ScrollView,
      {
        horizontal: true,
        showsHorizontalScrollIndicator: false,
        style: { marginHorizontal: -props.gutter, overflow: "visible" },
        contentContainerStyle: { paddingHorizontal: 20, paddingTop: 2, paddingBottom: 10, gap: 8 }
      },
      React.createElement(FilterCapsule, {
        label: selectedEnvironment ? selectedEnvironment.label : "All environments",
        accessibilityLabel: "Filter threads by environment",
        active: selectedEnvironment !== undefined,
        expanded: open === "environment",
        onPress: function () { setOpen(open === "environment" ? null : "environment"); }
      }),
      React.createElement(FilterCapsule, {
        label: selectedProject ? selectedProject.label : "All projects",
        accessibilityLabel: "Filter threads by project",
        active: selectedProject !== undefined,
        expanded: open === "project",
        onPress: function () { setOpen(open === "project" ? null : "project"); }
      }),
      filtered
        ? React.createElement(
            _rn.Pressable,
            {
              accessibilityRole: "button",
              accessibilityLabel: "Reset thread filters",
              onPress: function () {
                props.onEnvironmentChange(null);
                props.onProjectChange(null);
                setOpen(null);
              },
              style: { height: 32, width: 32, alignItems: "center", justifyContent: "center" }
            },
            React.createElement(_symbol.SymbolView, {
              name: "xmark.circle.fill",
              size: 18,
              tintColorClassName: "accent-icon-muted"
            })
          )
        : null
    ),
    panel
  );
}

exports.ThreadListFilters = ThreadListFilters;
