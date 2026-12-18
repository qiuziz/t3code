"use strict";
// Hermes on HarmonyOS (RNOH 0.88.1) is compiled without ICU/Intl.
// Provide safe, lightweight Intl constructors so gt-react-native and @t3tools/client-runtime boot cleanly.
(function installHarmonyIntl() {
  var g = typeof globalThis !== "undefined" ? globalThis : global;
  if (!g.Intl) g.Intl = {};
  var IntlObj = g.Intl;

  function normLocale(locales) {
    if (Array.isArray(locales) && locales.length > 0 && typeof locales[0] === "string") return locales[0];
    if (typeof locales === "string" && locales.length > 0) return locales;
    return "en-US";
  }

  function addCommas(intPart) {
    return intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",");
  }

  if (typeof IntlObj.NumberFormat !== "function") {
    function NumberFormat(locales, options) {
      if (!(this instanceof NumberFormat)) return new NumberFormat(locales, options);
      this._locale = normLocale(locales);
      this._opts = options || {};
    }
    NumberFormat.supportedLocalesOf = function (locales) {
      return Array.isArray(locales) ? locales.slice() : locales ? [String(locales)] : [];
    };
    NumberFormat.prototype.resolvedOptions = function () {
      return Object.assign({
        locale: this._locale,
        numberingSystem: "latn",
        style: this._opts.style || "decimal",
        useGrouping: this._opts.useGrouping !== false,
        minimumIntegerDigits: this._opts.minimumIntegerDigits || 1,
        minimumFractionDigits: this._opts.minimumFractionDigits != null ? this._opts.minimumFractionDigits : 0,
        maximumFractionDigits: this._opts.maximumFractionDigits != null ? this._opts.maximumFractionDigits : 3,
      }, this._opts);
    };
    NumberFormat.prototype.format = function (value) {
      var num = Number(value);
      if (!isFinite(num)) return String(num);
      var o = this._opts;
      var style = o.style || "decimal";
      var neg = num < 0;
      var abs = Math.abs(num);
      if (style === "percent") abs = abs * 100;
      var suffix = "";
      if (o.notation === "compact") {
        if (abs >= 1e9) { abs /= 1e9; suffix = "B"; }
        else if (abs >= 1e6) { abs /= 1e6; suffix = "M"; }
        else if (abs >= 1e3) { abs /= 1e3; suffix = "K"; }
      }
      var minF = o.minimumFractionDigits != null ? o.minimumFractionDigits : (style === "currency" ? 2 : 0);
      var maxF = o.maximumFractionDigits != null ? o.maximumFractionDigits : (style === "currency" ? 2 : (suffix ? 1 : 3));
      if (maxF < minF) maxF = minF;
      var fixed = abs.toFixed(maxF);
      if (maxF > minF) {
        var parts = fixed.split(".");
        var frac = (parts[1] || "").replace(/0+$/, "");
        while (frac.length < minF) frac += "0";
        fixed = frac.length > 0 ? parts[0] + "." + frac : parts[0];
      }
      var sp = fixed.split(".");
      var intStr = o.useGrouping === false ? sp[0] : addCommas(sp[0]);
      var out = sp.length > 1 ? intStr + "." + sp[1] : intStr;
      out += suffix;
      if (style === "currency") {
        var sym = o.currency === "USD" ? "$" : (o.currency === "EUR" ? "€" : (o.currency === "CNY" ? "¥" : (o.currency ? o.currency + " " : "$")));
        out = sym + out;
      } else if (style === "percent") {
        out = out + "%";
      }
      return neg ? "-" + out : out;
    };
    NumberFormat.prototype.formatToParts = function (value) {
      return [{ type: "integer", value: this.format(value) }];
    };
    IntlObj.NumberFormat = NumberFormat;
  }

  var MONTHS_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  var DAYS_SHORT = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  function pad2(n) { return n < 10 ? "0" + n : String(n); }

  var _needsDateTimePolyfill = typeof IntlObj.DateTimeFormat !== "function";
  if (!_needsDateTimePolyfill) {
    try {
      var _probe = new IntlObj.DateTimeFormat("en-US", { hour: "2-digit", minute: "2-digit" }).format(new Date(0));
      if (typeof _probe !== "string" || _probe.length === 0 || _probe.indexOf("not implemented") !== -1) {
        _needsDateTimePolyfill = true;
      }
    } catch (_e) {
      _needsDateTimePolyfill = true;
    }
  }
  if (_needsDateTimePolyfill) {
    function DateTimeFormat(locales, options) {
      if (!(this instanceof DateTimeFormat)) return new DateTimeFormat(locales, options);
      this._locale = normLocale(locales);
      this._opts = options || {};
    }
    DateTimeFormat.supportedLocalesOf = function (locales) {
      return Array.isArray(locales) ? locales.slice() : locales ? [String(locales)] : [];
    };
    DateTimeFormat.prototype.resolvedOptions = function () {
      return Object.assign({
        locale: this._locale,
        calendar: "gregory",
        numberingSystem: "latn",
        timeZone: this._opts.timeZone || "Asia/Shanghai",
      }, this._opts);
    };
    DateTimeFormat.prototype.formatToParts = function (date) {
      var d = date instanceof Date ? date : new Date(date == null ? Date.now() : date);
      var isUtc = this._opts.timeZone === "UTC" || this._opts.timeZone === "Etc/UTC";
      var y = String(isUtc ? d.getUTCFullYear() : d.getFullYear());
      var m = pad2((isUtc ? d.getUTCMonth() : d.getMonth()) + 1);
      var day = pad2(isUtc ? d.getUTCDate() : d.getDate());
      var h = pad2(isUtc ? d.getUTCHours() : d.getHours());
      var min = pad2(isUtc ? d.getUTCMinutes() : d.getMinutes());
      var s = pad2(isUtc ? d.getUTCSeconds() : d.getSeconds());
      return [
        { type: "year", value: y },
        { type: "literal", value: "-" },
        { type: "month", value: m },
        { type: "literal", value: "-" },
        { type: "day", value: day },
        { type: "literal", value: " " },
        { type: "hour", value: h },
        { type: "literal", value: ":" },
        { type: "minute", value: min },
        { type: "literal", value: ":" },
        { type: "second", value: s },
      ];
    };
    DateTimeFormat.prototype.format = function (date) {
      var d = date instanceof Date ? date : new Date(date == null ? Date.now() : date);
      if (isNaN(d.getTime())) return "";
      var o = this._opts;
      var isUtc = o.timeZone === "UTC" || o.timeZone === "Etc/UTC";
      var yr = isUtc ? d.getUTCFullYear() : d.getFullYear();
      var mo = (isUtc ? d.getUTCMonth() : d.getMonth()) + 1;
      var da = isUtc ? d.getUTCDate() : d.getDate();
      var hr = isUtc ? d.getUTCHours() : d.getHours();
      var mi = isUtc ? d.getUTCMinutes() : d.getMinutes();
      var dw = isUtc ? d.getUTCDay() : d.getDay();
      var hasDate = o.year || o.month || o.day || o.weekday || o.dateStyle;
      var hasTime = o.hour || o.minute || o.second || o.timeStyle;
      if (this._locale === "en-CA" && o.year && o.month && o.day && !hasTime && !o.weekday) {
        return yr + "-" + pad2(mo) + "-" + pad2(da);
      }
      var parts = [];
      if (hasDate || !hasTime) {
        var dp = [];
        if (o.weekday) dp.push(DAYS_SHORT[dw]);
        if (o.month === "short" || o.month === "long") dp.push(MONTHS_SHORT[mo - 1] + " " + da);
        else if (o.month || o.day || o.dateStyle) dp.push(pad2(mo) + "/" + pad2(da));
        if (o.year) dp.push(String(yr));
        if (dp.length === 0) dp.push(yr + "-" + pad2(mo) + "-" + pad2(da));
        parts.push(dp.join(" "));
      }
      if (hasTime) {
        parts.push(pad2(hr) + ":" + pad2(mi));
      }
      return parts.join(" ");
    };
    IntlObj.DateTimeFormat = DateTimeFormat;
    Date.prototype.toLocaleTimeString = function (locales, options) {
      return new DateTimeFormat(locales, Object.assign({ hour: "2-digit", minute: "2-digit" }, options || {})).format(this);
    };
    Date.prototype.toLocaleDateString = function (locales, options) {
      return new DateTimeFormat(locales, Object.assign({ year: "numeric", month: "short", day: "numeric" }, options || {})).format(this);
    };
    Date.prototype.toLocaleString = function (locales, options) {
      return new DateTimeFormat(locales, Object.assign({ year: "numeric", month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" }, options || {})).format(this);
    };
  }

  if (typeof IntlObj.Collator !== "function") {
    function Collator(locales, options) {
      if (!(this instanceof Collator)) return new Collator(locales, options);
      this._locale = normLocale(locales);
      this._opts = options || {};
    }
    Collator.supportedLocalesOf = function () { return []; };
    Collator.prototype.compare = function (a, b) {
      var sa = String(a), sb = String(b);
      return sa < sb ? -1 : (sa > sb ? 1 : 0);
    };
    Collator.prototype.resolvedOptions = function () { return { locale: this._locale }; };
    IntlObj.Collator = Collator;
  }

  if (typeof IntlObj.RelativeTimeFormat !== "function") {
    function RelativeTimeFormat(locales, options) {
      if (!(this instanceof RelativeTimeFormat)) return new RelativeTimeFormat(locales, options);
      this._locale = normLocale(locales);
      this._opts = options || {};
    }
    RelativeTimeFormat.supportedLocalesOf = function () { return []; };
    RelativeTimeFormat.prototype.format = function (value, unit) {
      var v = Math.round(Number(value));
      var u = String(unit || "second").replace(/s$/, "");
      var abs = Math.abs(v);
      var plural = abs === 1 ? u : u + "s";
      if (v === 0) return "now";
      return v < 0 ? abs + " " + plural + " ago" : "in " + abs + " " + plural;
    };
    RelativeTimeFormat.prototype.formatToParts = function (value, unit) {
      return [{ type: "literal", value: this.format(value, unit) }];
    };
    RelativeTimeFormat.prototype.resolvedOptions = function () { return { locale: this._locale }; };
    IntlObj.RelativeTimeFormat = RelativeTimeFormat;
  }

  if (typeof IntlObj.ListFormat !== "function") {
    function ListFormat(locales, options) {
      if (!(this instanceof ListFormat)) return new ListFormat(locales, options);
      this._locale = normLocale(locales);
      this._opts = options || {};
    }
    ListFormat.supportedLocalesOf = function () { return []; };
    ListFormat.prototype.format = function (list) {
      return Array.from(list || []).join(", ");
    };
    ListFormat.prototype.resolvedOptions = function () { return { locale: this._locale }; };
    IntlObj.ListFormat = ListFormat;
  }

  if (typeof console !== "undefined" && typeof console.error === "function" && !console.__t3StackPatched) {
    var origErr = console.error.bind(console);
    console.__t3StackPatched = true;
    console.error = function () {
      for (var i = 0; i < arguments.length; i++) {
        var a = arguments[i];
        if (a && typeof a === "object" && typeof a.stack === "string") {
          origErr("[T3JSStack]", a.message || "", a.stack.slice(0, 1200));
        }
      }
      return origErr.apply(console, arguments);
    };
  }
})();
