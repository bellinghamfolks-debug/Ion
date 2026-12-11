// Mihrab admin dashboard. Plain browser JavaScript, no build step.
// Every value from the server is placed with textContent, never innerHTML.
"use strict";

const API = "/admin/api";
const STATUS = { draft: "مسودة", in_review: "بانتظار المراجعة", approved: "معتمدة", rejected: "مرفوضة", published: "منشورة", archived: "مؤرشفة" };
const ROLES = { owner: "مالك", editor: "محرر", reviewer: "مراجع", viewer: "مطّلع" };
const ERRORS = {
  self_review: "يراجع النسخة شخص غير الذي رفعها أو أرسلها للمراجعة.",
  invalid_state: "لا يمكن تنفيذ هذا الإجراء في حالة النسخة الحالية.",
  forbidden: "دورك لا يسمح بهذا الإجراء.",
  duplicate_key: "يوجد عنصر بهذا المفتاح.",
  invalid_json_file: "الملف ليس JSON صالحًا.",
  not_a_sqlite_file: "الملف ليس قاعدة SQLite.",
  invalid_version: "رقم النسخة يجب أن يكون أكبر من آخر نسخة.",
  cannot_demote_self: "لا يمكنك تغيير دورك بنفسك؛ اطلب ذلك من مالك آخر.",
  last_owner: "يجب أن يبقى مالك واحد فعّال على الأقل.",
  not_editable: "يمكن تعديل المسودات فقط.",
  file_too_large: "الملف أكبر من الحد المسموح.",
  unauthenticated: "انتهت جلسة الدخول. أعد تحميل الصفحة.",
  missing_field: "حقل مطلوب ناقص.",
  not_an_admin: "حسابك ليس ضمن مشرفي اللوحة.",
};

let me = null;
let currentItem = null;
let auditBefore = 0;

// ------------------------------------------------------------------ helpers
function h(tag, attrs = {}, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs)) {
    if (v === undefined || v === null || v === false) continue;
    if (k === "class") el.className = v;
    else if (k.startsWith("on")) el.addEventListener(k.slice(2), v);
    else el.setAttribute(k, v === true ? "" : String(v));
  }
  for (const c of children.flat()) {
    if (c === null || c === undefined) continue;
    el.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return el;
}
const $ = (id) => document.getElementById(id);
const can = (p) => !!me && me.permissions.includes(p);
const fmtDate = (s) => (s ? new Date(s).toLocaleString("ar-SA-u-ca-gregory-nu-latn", { dateStyle: "medium", timeStyle: "short" }) : "–");
const fmtBytes = (n) => (n >= 1048576 ? `${(n / 1048576).toFixed(1)} MB` : `${Math.ceil(n / 1024)} KB`);

function toast(message, isError = false) {
  const t = $("toast");
  t.textContent = message;
  t.className = isError ? "toast error" : "toast";
  t.hidden = false;
  clearTimeout(toast.timer);
  toast.timer = setTimeout(() => { t.hidden = true; }, 5000);
}

async function api(method, path, body, headers = {}) {
  const init = { method, headers: { ...headers }, credentials: "same-origin" };
  if (body instanceof Blob || body instanceof ArrayBuffer) init.body = body;
  else if (body !== undefined) { init.body = JSON.stringify(body); init.headers["Content-Type"] = "application/json"; }
  const res = await fetch(API + path, init);
  const data = res.headers.get("Content-Type")?.includes("json") ? await res.json() : null;
  if (!res.ok) {
    const code = data?.error ?? `http_${res.status}`;
    throw new Error(ERRORS[code] ?? data?.message ?? code);
  }
  return data;
}

async function run(action, okMessage) {
  try {
    await action();
    if (okMessage) toast(okMessage);
  } catch (e) {
    toast(e.message, true);
  }
}

function fill(tbodyId, rows, emptyText = "لا توجد بيانات") {
  const tbody = $(tbodyId);
  tbody.replaceChildren(...(rows.length ? rows : [h("tr", {}, h("td", { colspan: 8, class: "hint" }, emptyText))]));
}

function applyPermissions() {
  for (const el of document.querySelectorAll("[data-needs]")) el.hidden = !can(el.dataset.needs);
}

function formObject(form) {
  const out = {};
  for (const el of form.elements) {
    if (!el.name) continue;
    out[el.name] = el.type === "checkbox" ? el.checked : el.value.trim();
  }
  return out;
}

// ------------------------------------------------------------------ tabs
const loaders = {};
function showTab(name) {
  for (const b of document.querySelectorAll(".tabs button")) b.setAttribute("aria-selected", String(b.dataset.tab === name));
  for (const s of document.querySelectorAll(".panel")) s.hidden = s.id !== `tab-${name}`;
  loaders[name]?.();
}

// ------------------------------------------------------------------ content
loaders.content = () => run(async () => {
  const items = await api("GET", "/items");
  fill("items", items.map((i) => h("tr", {},
    h("td", { class: "mono" }, i.key), h("td", {}, i.title), h("td", {}, i.kind),
    h("td", {}, i.published_version ?? "–"), h("td", {}, i.pending_reviews || "–"),
    h("td", {}, h("button", { class: "secondary", onclick: () => openItem(i) }, "النسخ")))));
  const manifests = await api("GET", "/manifests");
  fill("manifests", manifests.map((m) => h("tr", {},
    h("td", {}, m.version), h("td", { class: "mono" }, m.key_id), h("td", {}, m.created_by), h("td", {}, fmtDate(m.created_at)))));
});

async function openItem(item) {
  currentItem = item;
  $("versions").hidden = false;
  $("versions-title").textContent = `نسخ ${item.title} (${item.key})`;
  await loadVersions();
  $("versions").scrollIntoView({ behavior: "smooth" });
}

async function loadVersions() {
  if (!currentItem) return;
  await run(async () => {
    const versions = await api("GET", `/items/${encodeURIComponent(currentItem.id)}/versions`);
    fill("version-rows", versions.map((v) => {
      const actions = [];
      const mine = v.created_by === me.email || v.submitted_by === me.email;
      if ((v.status === "draft" || v.status === "rejected") && can("content.write")) {
        actions.push(h("button", { onclick: () => versionAction(v, "submit") }, "إرسال للمراجعة"));
      }
      if (v.status === "in_review" && can("content.review") && !mine) {
        actions.push(h("button", { onclick: () => versionAction(v, "approve") }, "اعتماد"));
        actions.push(h("button", { class: "danger", onclick: () => versionAction(v, "reject") }, "رفض"));
      }
      if (v.status === "approved" && can("content.publish")) {
        actions.push(h("button", { onclick: () => versionAction(v, "publish") }, "نشر للتطبيق"));
      }
      return h("tr", {},
        h("td", {}, v.version),
        h("td", {}, h("span", { class: `badge ${v.status}` }, STATUS[v.status] ?? v.status)),
        h("td", {}, fmtBytes(v.bytes)),
        h("td", { class: "mono", title: v.sha256 }, v.sha256.slice(0, 16) + "…"),
        h("td", {}, v.created_by, h("br"), fmtDate(v.created_at), v.notes ? h("div", { class: "hint" }, v.notes) : null),
        h("td", {}, v.reviewed_by ? [v.reviewed_by, h("br"), v.review_note || ""] : "–"),
        h("td", {}, h("div", { class: "actions" }, actions)));
    }), "لا توجد نسخ بعد");
  });
}

async function versionAction(v, action) {
  let body;
  if (action === "approve" || action === "reject") {
    const note = prompt(action === "reject" ? "سبب الرفض (مطلوب):" : "ملاحظة المراجعة (اختيارية):", "");
    if (note === null) return;
    body = { note };
  }
  if (action === "publish" && !confirm(`نشر النسخة ${v.version}؟ ستصل إلى كل مستخدمي التطبيق عند تحديثهم.`)) return;
  const labels = { submit: "أُرسلت للمراجعة", approve: "اعتُمدت", reject: "رُفضت", publish: "نُشرت ووُقّع البيان" };
  await run(() => api("POST", `/versions/${encodeURIComponent(v.id)}/${action}`, body), labels[action]);
  await loadVersions();
  loaders.content();
}

function bindContent() {
  $("item-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const form = e.target;
    run(async () => {
      await api("POST", "/items", formObject(form));
      form.reset();
      loaders.content();
    }, "أُضيف العنصر");
  });
  $("upload-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const form = e.target;
    const file = form.elements.file.files[0];
    if (!file || !currentItem) return;
    const headers = { "Content-Type": "application/octet-stream" };
    if (form.elements.version.value.trim()) headers["X-Version"] = form.elements.version.value.trim();
    // Header values must be ASCII; encode notes so Arabic text survives.
    if (form.elements.notes.value.trim()) headers["X-Notes"] = encodeURIComponent(form.elements.notes.value.trim());
    run(async () => {
      await api("PUT", `/items/${encodeURIComponent(currentItem.id)}/versions`, file, headers);
      form.reset();
      await loadVersions();
    }, "رُفعت المسودة");
  });
  $("rebuild").addEventListener("click", () => {
    if (!confirm("إعادة توقيع بيان المحتوى بالنسخ المنشورة الحالية؟")) return;
    run(async () => { await api("POST", "/manifest/rebuild"); loaders.content(); }, "وُقّع بيان جديد");
  });
}

// ------------------------------------------------------------------ config
loaders.config = () => run(async () => {
  const cfg = await api("GET", "/config");
  $("config-version").textContent = cfg.live.configVersion;
  $("minversion-form").elements.minSupportedVersion.value = cfg.live.minSupportedVersion ?? "";
  fill("flags", cfg.flags.map((f) => h("tr", {},
    h("td", { class: "mono" }, f.key), h("td", {}, f.enabled ? "نعم" : "لا"), h("td", {}, `${f.rollout_percent}%`),
    h("td", { class: "mono" }, f.min_app_version ?? "–"), h("td", {}, f.description),
    h("td", {}, h("div", { class: "actions" },
      can("config.write") ? h("button", { class: "secondary", onclick: () => editFlag(f) }, "تعديل") : null,
      can("config.write") ? h("button", { class: "danger", onclick: () => removeConfig("flags", f.key) }, "حذف") : null)))));
  fill("values", cfg.values.map((v) => h("tr", {},
    h("td", { class: "mono" }, v.key), h("td", { class: "wrap" }, v.value), h("td", {}, `${v.updated_by} · ${fmtDate(v.updated_at)}`),
    h("td", {}, can("config.write") ? h("button", { class: "danger", onclick: () => removeConfig("values", v.key) }, "حذف") : null))));
});

function editFlag(f) {
  const form = $("flag-form");
  form.elements.key.value = f.key;
  form.elements.enabled.checked = !!f.enabled;
  form.elements.rolloutPercent.value = f.rollout_percent;
  form.elements.minAppVersion.value = f.min_app_version ?? "";
  form.elements.description.value = f.description;
  form.elements.key.focus();
}

function removeConfig(kind, key) {
  if (!confirm(`حذف ${key}؟`)) return;
  run(async () => { await api("DELETE", `/${kind}/${encodeURIComponent(key)}`); loaders.config(); }, "حُذف");
}

function bindConfig() {
  $("flag-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const f = formObject(e.target);
    run(async () => {
      await api("PUT", `/flags/${encodeURIComponent(f.key)}`, {
        enabled: f.enabled, rolloutPercent: Number(f.rolloutPercent), minAppVersion: f.minAppVersion, description: f.description });
      e.target.reset();
      loaders.config();
    }, "حُفظت الميزة");
  });
  $("value-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const f = formObject(e.target);
    run(async () => { await api("PUT", `/values/${encodeURIComponent(f.key)}`, { value: f.value }); e.target.reset(); loaders.config(); }, "حُفظت القيمة");
  });
  $("minversion-form").addEventListener("submit", (e) => {
    e.preventDefault();
    run(async () => { await api("PUT", "/min-version", formObject(e.target)); loaders.config(); }, "حُفظت أقل نسخة");
  });
}

// ------------------------------------------------------------------ announcements
loaders.announcements = () => run(async () => {
  const list = await api("GET", "/announcements");
  fill("announcements", list.map((a) => h("tr", {},
    h("td", {}, a.title_ar, h("div", { class: "hint", dir: "ltr" }, a.title_en)),
    h("td", {}, h("span", { class: `badge ${a.status}` }, STATUS[a.status] ?? a.status)),
    h("td", {}, fmtDate(a.published_at)), h("td", {}, fmtDate(a.expires_at)),
    h("td", {}, h("div", { class: "actions" },
      a.status === "draft" && can("announcements.write") ? h("button", { class: "secondary", onclick: () => editAnnouncement(a) }, "تعديل") : null,
      a.status === "draft" && can("announcements.publish") ? h("button", { onclick: () => annAction(a, "publish") }, "نشر") : null,
      a.status !== "archived" && can("announcements.publish") ? h("button", { class: "danger", onclick: () => annAction(a, "archive") }, "أرشفة") : null)))));
});

function toLocalInput(iso) {
  if (!iso) return "";
  const d = new Date(iso);
  const pad = (n) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function editAnnouncement(a) {
  const form = $("ann-form");
  form.elements.id.value = a.id;
  form.elements.titleAr.value = a.title_ar;
  form.elements.titleEn.value = a.title_en;
  form.elements.bodyAr.value = a.body_ar;
  form.elements.bodyEn.value = a.body_en;
  form.elements.expiresAt.value = toLocalInput(a.expires_at);
  $("ann-summary").textContent = "تعديل المسودة";
  form.closest("details").open = true;
  form.elements.titleAr.focus();
}

function annAction(a, action) {
  const question = action === "publish" ? "نشر الإعلان لكل مستخدمي التطبيق؟" : "أرشفة الإعلان وإخفاؤه من التطبيق؟";
  if (!confirm(question)) return;
  run(async () => { await api("POST", `/announcements/${encodeURIComponent(a.id)}/${action}`); loaders.announcements(); },
    action === "publish" ? "نُشر الإعلان" : "أُرشف الإعلان");
}

function bindAnnouncements() {
  $("ann-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const form = e.target;
    const f = formObject(form);
    const body = { titleAr: f.titleAr, titleEn: f.titleEn, bodyAr: f.bodyAr, bodyEn: f.bodyEn,
      expiresAt: f.expiresAt ? new Date(f.expiresAt).toISOString() : "" };
    run(async () => {
      if (f.id) await api("PUT", `/announcements/${encodeURIComponent(f.id)}`, body);
      else await api("POST", "/announcements", body);
      form.reset();
      form.elements.id.value = "";
      $("ann-summary").textContent = "إعلان جديد";
      loaders.announcements();
    }, "حُفظت المسودة");
  });
}

// ------------------------------------------------------------------ users
loaders.users = () => run(async () => {
  const users = await api("GET", "/users");
  fill("users", users.map((u) => h("tr", {},
    h("td", { class: "mono" }, u.email), h("td", {}, u.display_name || "–"), h("td", {}, ROLES[u.role] ?? u.role),
    h("td", {}, u.disabled ? "موقوف" : "فعّال"), h("td", {}, `${u.created_by} · ${fmtDate(u.created_at)}`))));
});

function bindUsers() {
  $("user-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const f = formObject(e.target);
    run(async () => {
      await api("PUT", `/users/${encodeURIComponent(f.email.toLowerCase())}`, { role: f.role, displayName: f.displayName, disabled: f.disabled });
      e.target.reset();
      loaders.users();
    }, "حُفظ المشرف");
  });
}

// ------------------------------------------------------------------ audit, diagnostics, usage
function auditRow(a) {
  return h("tr", {},
    h("td", {}, fmtDate(a.at)), h("td", {}, a.actor), h("td", {}, ROLES[a.role] ?? a.role),
    h("td", { class: "mono" }, a.action), h("td", { class: "mono" }, `${a.target_type}:${a.target_id}`),
    h("td", { class: "mono wrap" }, a.detail));
}

loaders.audit = () => {
  if (!can("audit.read")) { fill("audit", [], "دورك لا يتيح قراءة السجل"); return; }
  run(async () => {
    const rows = await api("GET", "/audit?limit=100");
    auditBefore = rows.length ? rows[rows.length - 1].id : 0;
    fill("audit", rows.map(auditRow));
  });
};

function bindAudit() {
  $("audit-more").addEventListener("click", () => run(async () => {
    if (!auditBefore) return;
    const rows = await api("GET", `/audit?limit=100&before=${auditBefore}`);
    if (!rows.length) { toast("لا توجد سجلات أقدم"); return; }
    auditBefore = rows[rows.length - 1].id;
    $("audit").append(...rows.map(auditRow));
  }));
}

loaders.diagnostics = () => {
  if (!can("diagnostics.read")) { fill("diagnostics", [], "دورك لا يتيح قراءة التشخيص"); return; }
  run(async () => {
    const rows = await api("GET", "/diagnostics");
    fill("diagnostics", rows.map((d) => h("tr", {},
      h("td", {}, fmtDate(d.received_at)), h("td", { class: "mono" }, d.app_version), h("td", {}, d.os),
      h("td", { class: "mono" }, d.kind), h("td", { class: "mono wrap" }, d.report))));
  });
};

loaders.usage = () => run(async () => {
  const rows = await api("GET", "/usage");
  fill("usage", rows.map((u) => h("tr", {}, h("td", { class: "mono" }, u.day), h("td", { class: "mono" }, u.metric), h("td", {}, u.count))));
});

// ------------------------------------------------------------------ start
async function start() {
  for (const b of document.querySelectorAll(".tabs button")) b.addEventListener("click", () => showTab(b.dataset.tab));
  bindContent(); bindConfig(); bindAnnouncements(); bindUsers(); bindAudit();
  try {
    me = await api("GET", "/me");
  } catch (e) {
    $("who").textContent = e.message;
    document.querySelector("main").hidden = true;
    return;
  }
  $("who").textContent = `${me.displayName || me.email} · ${ROLES[me.role] ?? me.role}`;
  applyPermissions();
  showTab("content");
}

document.addEventListener("DOMContentLoaded", start);
