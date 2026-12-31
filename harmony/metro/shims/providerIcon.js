"use strict";
// Harmony shim for ProviderIcon: uses expo-image for remote icons and removes
// negative badge margin so provider initials never overlap the glyph.
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var useId = React.useId;
var useState = React.useState;
var RN = require("react-native");
var View = RN.View;
var ExpoImage = require("expo-image").Image;
var SvgMod = require("react-native-svg");
var Svg = SvgMod.Svg;
var Defs = SvgMod.Defs;
var LinearGradient = SvgMod.LinearGradient;
var Path = SvgMod.Path;
var Stop = SvgMod.Stop;
var displayMod = require("@t3tools/client-runtime/state/provider-instance-display");
var threadProvMod = require("@t3tools/client-runtime/state/thread-provider-instance");
var acpRegistryMod = require("@t3tools/contracts/acpRegistry");
var providerClientsMod = require("@t3tools/client-runtime/provider-clients");
var appearanceMod = require("../../../apps/mobile/src/features/settings/appearance/AppearancePreferencesProvider");
var AppText = require("../../../apps/mobile/src/components/ui/AppText").AppText;

exports.providerInstanceNameLabel = threadProvMod.providerInstanceNameLabel;

function AcpRegistryFallbackIcon(props) {
  var size = props.size;
  var color = props.color;
  // Clean 24x24 geometric terminal-spark mark (never squishes 576x220 letters into 14px).
  return React.createElement(
    Svg,
    { width: size, height: size, viewBox: "0 0 24 24", fill: "none" },
    React.createElement(Path, {
      fill: color,
      fillRule: "evenodd",
      clipRule: "evenodd",
      d: "M12 2.5a9.5 9.5 0 1 0 0 19 9.5 9.5 0 0 0 0-19Zm-4.2 6.3a.9.9 0 0 1 1.27 0l2.6 2.6a.9.9 0 0 1 0 1.27l-2.6 2.6a.9.9 0 1 1-1.27-1.27L9.76 12 7.8 10.07a.9.9 0 0 1 0-1.27Zm4.7 5.5a.9.9 0 0 1 .9-.9h3a.9.9 0 1 1 0 1.8h-3a.9.9 0 0 1-.9-.9Z",
    }),
  );
}

function AcpRegistryProviderIcon(props) {
  var iconUrl = acpRegistryMod.resolveOfficialAcpRegistryIconUrl(props.iconUrl);
  var state = useState(null);
  var image = state[0];
  var setImage = state[1];
  var currentImage = image && image.iconUrl === iconUrl ? image : null;
  var loaded = currentImage ? currentImage.status === "loaded" : false;
  var failed = currentImage ? currentImage.status === "failed" : false;
  var isSvgUrl = typeof iconUrl === "string" && /\.svg(\?|$)/i.test(iconUrl);

  return React.createElement(
    View,
    {
      style: {
        width: props.size,
        height: props.size,
        alignItems: "center",
        justifyContent: "center",
        overflow: "hidden",
      },
    },
    !loaded || isSvgUrl
      ? React.createElement(AcpRegistryFallbackIcon, { color: props.color, size: props.size })
      : null,
    iconUrl !== null && !failed && !isSvgUrl
      ? React.createElement(ExpoImage, {
          accessibilityIgnoresInvertColors: true,
          cachePolicy: "memory-disk",
          contentFit: "contain",
          recyclingKey: iconUrl,
          source: { uri: iconUrl },
          style: {
            position: "absolute",
            width: props.size,
            height: props.size,
            opacity: loaded ? 1 : 0,
            tintColor: props.color,
          },
          onError: function () {
            setImage({ iconUrl: iconUrl, status: "failed" });
          },
          onLoad: function () {
            setImage({ iconUrl: iconUrl, status: "loaded" });
          },
        })
      : null,
  );
}

function ProviderIcon(props) {
  var themeAppearance = appearanceMod.useAppearancePreferences().themeAppearance;
  var isDarkMode = themeAppearance === "dark";
  var gradientId = useId();
  var size = props.size != null ? props.size : 16;
  var mono = isDarkMode ? "#e5e5e5" : "#171717";

  if (
    props.provider &&
    (props.provider.trim().toLowerCase() === "antigravity" ||
      props.provider.trim().toLowerCase() === "gemini")
  ) {
    return React.createElement(
      Svg,
      { width: size, height: size, viewBox: "0 0 24 24", fill: "none" },
      React.createElement(Path, {
        fill: "#4285F4",
        d: "M12 1C12.3 7.2 16.8 11.7 23 12C16.8 12.3 12.3 16.8 12 23C11.7 16.8 7.2 12.3 1 12C7.2 11.7 11.7 7.2 12 1Z",
      }),
    );
  }
  if (props.provider === "acpRegistry") {
    return React.createElement(AcpRegistryProviderIcon, {
      color: mono,
      iconUrl: props.iconUrl,
      size: size,
    });
  }
  if (props.provider === "claudeAgent") {
    return React.createElement(
      Svg,
      { width: size, height: size, viewBox: "0 0 256 257", fill: "none" },
      React.createElement(Path, {
        fill: "#D97757",
        d: "m50.228 170.321 50.357-28.257.843-2.463-.843-1.361h-2.462l-8.426-.518-28.775-.778-24.952-1.037-24.175-1.296-6.092-1.297L0 125.796l.583-3.759 5.12-3.434 7.324.648 16.202 1.101 24.304 1.685 17.629 1.037 26.118 2.722h4.148l.583-1.685-1.426-1.037-1.101-1.037-25.147-17.045-27.22-18.017-14.258-10.37-7.713-5.25-3.888-4.925-1.685-10.758 7-7.713 9.397.649 2.398.648 9.527 7.323 20.35 15.75L94.817 91.9l3.889 3.24 1.555-1.102.195-.777-1.75-2.917-14.453-26.118-15.425-26.572-6.87-11.018-1.814-6.61c-.648-2.723-1.102-4.991-1.102-7.778l7.972-10.823L71.42 0 82.05 1.426l4.472 3.888 6.61 15.101 10.694 23.786 16.591 32.34 4.861 9.592 2.592 8.879.973 2.722h1.685v-1.556l1.36-18.211 2.528-22.36 2.463-28.776.843-8.1 4.018-9.722 7.971-5.25 6.222 2.981 5.12 7.324-.713 4.73-3.046 19.768-5.962 30.98-3.889 20.739h2.268l2.593-2.593 10.499-13.934 17.628-22.036 7.778-8.749 9.073-9.657 5.833-4.601h11.018l8.1 12.055-3.628 12.443-11.342 14.388-9.398 12.184-13.48 18.147-8.426 14.518.778 1.166 2.01-.194 30.46-6.481 16.462-2.982 19.637-3.37 8.88 4.148.971 4.213-3.5 8.62-20.998 5.184-24.628 4.926-36.682 8.685-.454.324.519.648 16.526 1.555 7.065.389h17.304l32.21 2.398 8.426 5.574 5.055 6.805-.843 5.184-12.962 6.611-17.498-4.148-40.83-9.721-14-3.5h-1.944v1.167l11.666 11.406 21.387 19.314 26.767 24.887 1.36 6.157-3.434 4.86-3.63-.518-23.526-17.693-9.073-7.972-20.545-17.304h-1.36v1.814l4.73 6.935 25.017 37.59 1.296 11.536-1.814 3.76-6.481 2.268-7.13-1.297-14.647-20.544-15.1-23.138-12.185-20.739-1.49.843-7.194 77.448-3.37 3.953-7.778 2.981-6.48-4.925-3.436-7.972 3.435-15.749 4.148-20.544 3.37-16.333 3.046-20.285 1.815-6.74-.13-.454-1.49.194-15.295 20.999-23.267 31.433-18.406 19.702-4.407 1.75-7.648-3.954.713-7.064 4.277-6.286 25.47-32.405 15.36-20.092 9.917-11.6-.065-1.686h-.583L44.07 198.125l-12.055 1.555-5.185-4.86.648-7.972 2.463-2.593 20.35-13.999-.064.065Z",
      }),
    );
  }

  var client = providerClientsMod.getProviderClient(props.provider);
  var packageIcon =
    props.provider === "openrouter"
      ? providerClientsMod.openRouterIcon
      : props.provider === "xai" || props.provider === "grok"
        ? providerClientsMod.xaiIcon
        : props.provider === "elevenlabs"
          ? providerClientsMod.elevenLabsIcon
          : client && client.icon;

  if (packageIcon) {
    var themeFill = function (fill) {
      return isDarkMode ? fill.dark : fill.light;
    };
    return React.createElement(
      Svg,
      { width: size, height: size, viewBox: packageIcon.viewBox, fill: "none" },
      React.createElement(
        Defs,
        null,
        packageIcon.paths.map(function (p) {
          if (!p.gradient) return null;
          return React.createElement(
            LinearGradient,
            {
              key: p.d,
              id: gradientId + "-" + idx,
              x1: p.gradient.x1,
              y1: p.gradient.y1,
              x2: p.gradient.x2,
              y2: p.gradient.y2,
              gradientUnits: "userSpaceOnUse",
            },
            p.gradient.stops.map(function (stop) {
              return React.createElement(Stop, {
                key: stop.offset,
                offset: stop.offset,
                stopColor: stop.color,
              });
            }),
          );
        }),
      ),
      packageIcon.paths.map(function (p) {
        return React.createElement(Path, {
          key: p.d,
          d: p.d,
          fillRule: p.fillRule,
          fill:
            p.gradient && p.gradient.stops && p.gradient.stops.length > 0
              ? p.gradient.stops[0].color
              : themeFill(p.fill || packageIcon.fill),
        });
      }),
    );
  }

  return React.createElement(
    Svg,
    { width: size, height: size, viewBox: "100 100 411 411", fill: "none" },
    React.createElement(Path, {
      fill: mono,
      fillRule: "evenodd",
      clipRule: "evenodd",
      d: "M252.794 108.802C289.191 99.0484 326.265 110.305 351.148 135.135C385.113 126.072 422.85 134.862 449.492 161.505C476.136 188.149 484.925 225.888 475.862 259.85V259.854C500.696 284.735 511.95 321.81 502.198 358.207C492.447 394.602 464.161 421.084 430.215 430.217C421.083 464.162 394.603 492.448 358.206 502.199C321.812 511.951 284.734 500.693 259.852 475.864C225.887 484.927 188.15 476.137 161.507 449.495C134.864 422.851 126.073 385.111 135.136 351.149C110.304 326.266 99.0496 289.192 108.801 252.795C118.552 216.4 146.84 189.918 180.784 180.785C189.917 146.841 216.396 118.553 252.794 108.802ZM374.292 407.145C374.292 411.271 372.092 415.086 368.517 417.148L283.723 466.102C302.487 480.585 327.555 486.459 352.217 479.852C386.997 470.532 410.068 439.312 410.555 405.006V317.717C410.555 315.08 409.125 312.621 406.843 311.303L374.292 292.509V407.145ZM251.868 415.897C248.296 417.959 243.893 417.959 240.317 415.897L155.526 366.942C152.366 390.436 159.811 415.08 177.866 433.136H177.863C203.325 458.594 241.896 462.962 271.85 446.232L347.449 402.586C349.735 401.268 351.148 398.8 351.148 396.163V358.579L251.868 415.897ZM368.602 220.628C366.319 219.309 363.474 219.318 361.191 220.637L328.641 239.431L427.921 296.749C431.496 298.811 433.697 302.627 433.697 306.752V404.661C455.622 395.654 473.244 376.881 479.851 352.218C489.169 317.442 473.668 281.85 444.201 264.274L368.602 220.628ZM177.303 206.34C155.377 215.348 137.756 234.122 131.148 258.783C121.832 293.561 137.331 329.153 166.799 346.727L242.398 390.373C244.68 391.692 247.525 391.684 249.807 390.366L282.357 371.572L183.078 314.253C179.504 312.189 177.303 308.375 177.303 304.251V206.34ZM259.849 279.145V331.858L305.5 358.213L351.15 331.858V279.145L305.5 252.789L259.849 279.145ZM327.276 144.9C308.512 130.418 283.445 124.543 258.782 131.15C224.002 140.471 200.931 171.691 200.445 205.995V293.286C200.445 295.923 201.875 298.381 204.158 299.7L236.707 318.493V203.856C236.707 199.731 238.909 195.916 242.483 193.853L327.276 144.9ZM433.137 177.867C407.675 152.407 369.103 148.038 339.149 164.769L263.55 208.415C261.265 209.734 259.852 212.202 259.852 214.838V252.423L359.132 195.105C362.703 193.041 367.108 193.041 370.682 195.105L455.473 244.06C458.635 220.567 451.189 195.922 433.135 177.867H433.137Z",
    }),
  );
}

function ProviderInstanceIcon(props) {
  var themeAppearance = appearanceMod.useAppearancePreferences().themeAppearance;
  var isDarkMode = themeAppearance === "dark";
  var size = props.size != null ? props.size : 16;
  var accentColor = displayMod.normalizeProviderAccentColor(props.accentColor);
  var tab = displayMod.providerInstanceTabMetrics(size);
  var corner = props.badgePlacement === "corner";
  var labelText =
    props.badgeText != null
      ? props.badgeText
      : displayMod.providerInstanceInitials(props.displayName);

  var badge = props.showBadge
    ? React.createElement(
        View,
        {
          className: props.surfaceColor ? undefined : props.surfaceClassName || "border-screen",
          style: Object.assign(
            {
              height: tab.height + 2,
              borderRadius: tab.borderRadius,
              borderWidth: 1,
              backgroundColor: accentColor || (isDarkMode ? "#454545" : "#e4e4e7"),
              alignItems: "center",
              justifyContent: "center",
              overflow: "hidden",
              zIndex: 2,
            },
            corner
              ? { minWidth: Math.max(tab.cornerWidth + 6, 18), paddingHorizontal: 2 }
              : { paddingHorizontal: tab.paddingHorizontal, marginLeft: 3 },
            props.surfaceColor ? { borderColor: props.surfaceColor } : {},
          ),
        },
        React.createElement(
          AppText,
          {
            numberOfLines: 1,
            style: {
              fontSize: corner ? Math.max(7.5, tab.fontSize - 0.5) : tab.fontSize,
              fontWeight: "700",
              lineHeight: tab.height,
              letterSpacing: corner ? 0 : 0.2,
              includeFontPadding: false,
              color: accentColor
                ? displayMod.providerAccentForegroundColor(accentColor)
                : isDarkMode
                  ? "#ffffff"
                  : "#171717",
            },
          },
          labelText,
        ),
      )
    : null;

  return React.createElement(
    View,
    { style: { flexDirection: "row", alignItems: "center" } },
    React.createElement(ProviderIcon, {
      iconUrl: props.iconUrl,
      provider: props.provider,
      size: size,
    }),
    corner && badge
      ? React.createElement(
          View,
          {
            pointerEvents: "none",
            style: {
              position: "absolute",
              left: Math.max(0, size - tab.overlap),
              bottom: -tab.drop,
              width: 44,
              alignItems: "flex-start",
            },
          },
          badge,
        )
      : badge,
  );
}

exports.ProviderIcon = ProviderIcon;
exports.ProviderInstanceIcon = ProviderInstanceIcon;
