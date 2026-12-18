"use strict";

const HOLIDAY_CACHE_KEY = "overtime-holidays-v2";
const HOLIDAY_ATTEMPT_KEY = "overtime-holidays-attempt";
const HOLIDAY_SOURCES = [
  "https://registry.npmmirror.com/chinese-days/latest/files/dist/chinese-days.json",
  "https://cdn.jsdelivr.net/npm/chinese-days/dist/chinese-days.json",
];
const HOLIDAY_LIMIT = 262144;
let holidayMemoryCache = Object.create(null);
let holidayRequest = null;
let holidayUpdated = null;
let holidayAttempted = null;
let holidayLastYear = 0;

function parseChineseDays(data) {
  const calendars = Object.create(null);
  const counts = Object.create(null);
  const workYears = new Set();
  let lastYear = 0;
  for (const off of [true, false]) {
    const dates = off ? data.holidays : data.workdays;
    if (!dates || typeof dates !== "object" || Array.isArray(dates))
      throw Error("日历格式无效");
    for (const [key, value] of Object.entries(dates)) {
      const year = Number(key.slice(0, 4));
      if (
        !/^\d{4}-\d{2}-\d{2}$/.test(key) ||
        year < 2004 ||
        new Date(key + "T00:00:00Z").toISOString().slice(0, 10) !== key ||
        typeof value !== "string"
      )
        throw Error("日历日期无效");
      const calendar = (calendars[year] ??= {
        year,
        days: Object.create(null),
      });
      if (calendar.days[key]) throw Error("放假和补班日期冲突");
      calendar.days[key] = {
        isOffDay: off,
        name: value.split(",")[1] || (off ? "节假日" : "调休上班"),
      };
      if (off) {
        counts[year] = (counts[year] || 0) + 1;
        lastYear = Math.max(year, lastYear);
      } else {
        if (year > lastYear) throw Error("补班日期超出日历范围");
        workYears.add(year);
      }
    }
  }
  if (lastYear < 2027) throw Error("日历覆盖年份不足");
  for (let year = 2004; year <= lastYear; year++) {
    if (
      (counts[year] || 0) < 20 ||
      !workYears.has(year) ||
      !Object.hasOwn(data.holidays, year + "-01-01") ||
      !Object.hasOwn(data.holidays, year + "-10-01")
    )
      throw Error("日历不完整");
  }
  return { calendars, lastYear };
}

function installHolidayCalendar(data, source, updated) {
  const { calendars, lastYear } = parseChineseDays(data);
  if (lastYear < holidayLastYear) throw Error("日历覆盖年份回退");
  for (const calendar of Object.values(calendars)) calendar.source = source;
  holidayMemoryCache = calendars;
  holidayLastYear = lastYear;
  holidayUpdated = updated;
}

function initializeHolidayCalendar() {
  try {
    holidayAttempted =
      Number(localStorage.getItem(HOLIDAY_ATTEMPT_KEY)) || null;
    const saved = JSON.parse(localStorage.getItem(HOLIDAY_CACHE_KEY));
    if (
      saved &&
      Number.isFinite(saved.updated) &&
      saved.updated <= Date.now() &&
      new TextEncoder().encode(saved.text).length <= HOLIDAY_LIMIT
    ) {
      installHolidayCalendar(
        JSON.parse(saved.text),
        "chinese-days 缓存",
        saved.updated,
      );
      return;
    }
  } catch (_) {
    /* Private browsing or damaged cache. */
  }
  try {
    installHolidayCalendar(BUILT_IN_CHINESE_DAYS, "内置 chinese-days", null);
    return;
  } catch (_) {
    /* Independent offline fallback below. */
  }
  if (typeof BUILT_IN_HOLIDAYS !== "undefined") {
    for (const [key, notice] of Object.entries(BUILT_IN_HOLIDAYS)) {
      const year = Number(key);
      holidayMemoryCache[year] = {
        year,
        source: "内置 holiday-cn",
        days: parseHolidayCn(notice, year),
      };
    }
  }
}

async function downloadHolidayCalendar() {
  holidayAttempted = Date.now();
  try {
    localStorage.setItem(HOLIDAY_ATTEMPT_KEY, String(holidayAttempted));
  } catch (_) {}
  for (const url of HOLIDAY_SOURCES) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 8000);
    try {
      const response = await fetch(url, {
        signal: controller.signal,
        cache: "no-store",
      });
      if (response.status !== 200) throw Error("HTTP " + response.status);
      const text = await response.text();
      if (new TextEncoder().encode(text).length > HOLIDAY_LIMIT)
        throw Error("日历过大");
      const updated = Date.now();
      installHolidayCalendar(JSON.parse(text), "chinese-days", updated);
      try {
        localStorage.setItem(
          HOLIDAY_CACHE_KEY,
          JSON.stringify({ text, updated }),
        );
      } catch (error) {
        console.warn("节假日安排仅本次生效", error);
      }
      return true;
    } catch (error) {
      console.warn("节假日数据源不可用", url, error);
    } finally {
      clearTimeout(timer);
    }
  }
  return false;
}

function requestHolidayRefresh(force = false) {
  if (holidayRequest) return holidayRequest;
  const now = Date.now();
  const recent = (time, interval) =>
    Number.isFinite(time) && time <= now && now - time < interval;
  if (
    !force &&
    (recent(holidayUpdated, 7 * 86400000) || recent(holidayAttempted, 3600000))
  )
    return null;
  holidayRequest = downloadHolidayCalendar().finally(() => {
    holidayRequest = null;
  });
  return holidayRequest;
}

function loadHolidayCalendar(year) {
  // Navigating months never starts a download. Only wait for an ongoing
  // update if there is no local coverage for the selected year.
  return (
    holidayMemoryCache[year] ||
    (holidayRequest &&
      holidayRequest.then(() => holidayMemoryCache[year] || null))
  );
}
