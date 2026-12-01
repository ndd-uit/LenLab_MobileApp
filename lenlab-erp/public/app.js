import {
  money,
  number,
  date,
  escape as e,
  label,
  imageUrl,
  csv,
  filterRows,
} from "./utils.js";

const paths = {
  dashboard: "M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z",
  box: "m12 3 9 5v9l-9 5-9-5V8l9-5z M3 8l9 5 9-5 M12 13v9 M7 5l9 5",
  orders: "M6 3h12v19l-3-2-3 2-3-2-3 2V3z M9 8h6 M9 12h6",
  users:
    "M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2 M15 3a4 4 0 0 1 0 8 M22 21v-2a4 4 0 0 0-3-3.87 M13 7a4 4 0 1 1-8 0 4 4 0 0 1 8 0",
  review:
    "m12 3 2.8 5.7 6.2.9-4.5 4.4 1.1 6.2-5.6-3-5.6 3 1.1-6.2L3 9.6l6.2-.9L12 3z",
  image: "M3 3h18v18H3z M3 17l6-6 4 4 3-3 5 5 M16 7h.01",
  content: "M5 3h14v18H5z M8 7h8 M8 11h8 M8 15h5",
  tag: "M3 3h8l10 10-8 8L3 11V3z M7 7h.01",
  custom: "m12 3 2 6 7 3-7 2-2 7-2-7-7-2 7-3 2-6z",
  clock: "M12 7v5l3 2 M22 12a10 10 0 1 1-20 0 10 10 0 0 1 20 0",
  search: "m21 21-5-5 M18 10a8 8 0 1 1-16 0 8 8 0 0 1 16 0",
  plus: "M12 5v14 M5 12h14",
  arrow: "M5 12h14 M13 6l6 6-6 6",
  download: "M12 3v12 M7 10l5 5 5-5 M4 16v5h16v-5",
  refresh:
    "M20 7v5h-5 M4 17v-5h5 M6 7a7 7 0 0 1 12-2l2 3 M4 16l2 3a7 7 0 0 0 12-2",
  logout: "M9 4H4v16h5 M12 12h9 M17 8l4 4-4 4",
  close: "M6 6l12 12 M18 6 6 18",
  chevron: "m9 5 7 7-7 7",
  folder: "M3 7h7l2-3h9v16H3V7z",
  check: "m5 12 4 4L19 6",
  chart: "M3 3v18h18 M7 16l5-6 4 3 5-8",
  menu: "M3 6h18 M3 12h18 M3 18h18",
};
const icon = (name) =>
  `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[name] || paths.box}"/></svg>`;
const tag = (s) => `<span class="tag ${e(s)}">${e(label(s))}</span>`;
const nav = [
  ["dashboard", "Tổng quan", "dashboard"],
  ["orders", "Đơn hàng", "orders"],
  ["products", "Sản phẩm", "box"],
  ["inventory", "Kho hàng", "box"],
  ["customers", "Khách hàng", "users"],
  ["reviews", "Đánh giá & CSKH", "review"],
  ["cases", "Cần CSKH theo dõi", "users"],
  ["media", "Thư viện ảnh / video", "image"],
  ["content", "Quản lý nội dung", "content"],
  ["vouchers", "Khuyến mãi", "tag"],
  ["customs", "Đơn đặt riêng", "custom"],
  ["audit", "Nhật ký hoạt động", "clock"],
];
const titles = Object.fromEntries(nav.map(([key, title]) => [key, title]));
let token = sessionStorage.getItem("lenlab.erp.token"),
  user = JSON.parse(sessionStorage.getItem("lenlab.erp.user") || "null");
let route = "dashboard",
  version = 0,
  page = 1,
  rows = [],
  total = 0,
  metadata = {},
  resource = "products",
  productTab = "products",
  q = "",
  status = "all",
  stockTab = "inventory",
  contentTab = "blogs",
  bucket = "lenlab-images",
  prefix = "",
  mediaMode = "linked",
  lowOnly = false,
  revenueData;
let period = {
  from: new Date(Date.now() - 29 * 86400000).toLocaleDateString("en-CA"),
  to: new Date().toLocaleDateString("en-CA"),
};
const app = document.querySelector("#app"),
  dialog = document.querySelector("#editor");
let dialogVersion = 0,
  toastTimer;
function toast(message) {
  const t = document.querySelector("#toast");
  t.textContent = message;
  t.classList.add("show");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove("show"), 4200);
}
function failure(error) {
  return `<div class="error">${icon("box")}<strong>Không thể tải dữ liệu</strong><p>${e(error.message)}</p><button class="button" data-action="reload">${icon("refresh")} Thử lại</button></div>`;
}
async function api(path, options = {}) {
  const captured = token;
  const response = await fetch(`/api${path}`, {
    method: options.method || "GET",
    headers: {
      "Content-Type": "application/json",
      ...(captured ? { Authorization: `Bearer ${captured}` } : {}),
    },
    ...(options.body === undefined
      ? {}
      : { body: JSON.stringify(options.body) }),
    signal: AbortSignal.timeout(60000),
  });
  const raw = await response.text();
  let result;
  try {
    result = raw ? JSON.parse(raw) : null;
  } catch {
    throw Error("Backend trả về dữ liệu không hợp lệ.");
  }
  if (captured !== token) throw Error("Phiên đăng nhập đã thay đổi.");
  if (!response.ok) {
    if (response.status === 401 && captured) {
      logout();
      throw Error("Phiên hết hạn. Hãy đăng nhập lại.");
    }
    const msg = result?.error?.message || result?.message;
    throw Error(
      Array.isArray(msg)
        ? msg.join(" · ")
        : msg || `Yêu cầu thất bại (${response.status})`,
    );
  }
  return result;
}
function logout() {
  token = null;
  user = null;
  version++;
  dialog.close();
  sessionStorage.removeItem("lenlab.erp.token");
  sessionStorage.removeItem("lenlab.erp.user");
  login();
}
function login() {
  app.innerHTML = `<div class="login"><div class="login-art"><div class="brand"><span class="brand-mark">L</span><div>LENLAB<small>OPERATIONS WORKSPACE</small></div></div><div class="headline"><div class="eyebrow">TỪNG SỢI LEN. TỪNG ĐƠN HÀNG.</div><h1>Chăm chút sản phẩm.<br>Vận hành gọn gàng.</h1><p>Một không gian cho kho hàng, khách hàng và mọi hoạt động của LENLAB.</p></div><small>LENLAB · Hệ thống quản trị nội bộ</small><div class="orbit"></div></div><div class="login-form"><form id="login-form"><div class="eyebrow">CHÀO MỪNG TRỞ LẠI</div><h1>Đăng nhập quản trị</h1><p class="subtitle">Sử dụng tài khoản quản trị LENLAB của bạn.</p><label class="field">Email quản trị<input type="email" name="email" placeholder="admin@lenlab.local" autocomplete="username" required></label><label class="field">Mật khẩu<input type="password" name="password" placeholder="Nhập mật khẩu" autocomplete="current-password" required></label><div class="login-error" id="login-error" role="alert"></div><button class="button primary" type="submit">Đăng nhập ${icon("arrow")}</button><div class="login-footer">Chỉ tài khoản có quyền quản trị được truy cập.</div></form></div></div>`;
  document.querySelector("#login-form").onsubmit = async (event) => {
    event.preventDefault();
    const form = event.currentTarget,
      button = form.querySelector("button");
    button.disabled = true;
    document.querySelector("#login-error").textContent = "";
    try {
      const values = new FormData(form);
      const result = await api("/auth/login", {
        method: "POST",
        body: {
          email: values.get("email").trim(),
          password: values.get("password"),
        },
      });
      if (result.user?.role !== "admin")
        throw Error("Tài khoản này không có quyền quản trị.");
      token = result.accessToken;
      user = {
        id: result.user.id,
        name: result.user.fullName,
        email: result.user.email,
      };
      sessionStorage.setItem("lenlab.erp.token", token);
      sessionStorage.setItem("lenlab.erp.user", JSON.stringify(user));
      shell();
      await load();
    } catch (error) {
      document.querySelector("#login-error").textContent = error.message;
    } finally {
      button.disabled = false;
    }
  };
}
function shell() {
  app.innerHTML = `<div class="shell"><aside><div class="brand"><span class="brand-mark">L</span><div>LENLAB<small>OPERATIONS WORKSPACE</small></div></div><div class="nav-label">VẬN HÀNH</div><nav>${nav.slice(0, 6).map(navItem).join("")}</nav><div class="nav-label">NỘI DUNG & QUẢN TRỊ</div><nav>${nav.slice(6).map(navItem).join("")}</nav><div class="aside-footer"><div class="person"><span class="avatar">${e((user.name || "A").slice(0, 1))}</span><div><strong>${e(user.name || "Quản trị viên")}</strong><small>Quản trị hệ thống</small></div><button class="icon-button" data-action="logout" title="Đăng xuất" aria-label="Đăng xuất">${icon("logout")}</button></div></div></aside><div class="workspace"><header class="topbar"><div class="breadcrumb"><button class="icon-button mobile-toggle" data-action="menu" aria-label="Mở menu">${icon("menu")}</button><span>Không gian làm việc</span><span>/</span><strong id="crumb"></strong></div><div class="top-actions"><span class="muted" style="font-size:11px">${e(new Date().toLocaleDateString("vi-VN", { weekday: "short", day: "numeric", month: "long", year: "numeric" }))}</span><span class="pill"><i class="online"></i> ERP · Nội bộ</span><span class="avatar">${e((user.name || "A").slice(0, 1))}</span></div></header><main id="main"></main></div></div>`;
}
function navItem([key, title, ico]) {
  return `<a class="nav-link" href="#/${key}" data-route="${key}">${icon(ico)}<span>${title}</span></a>`;
}
function heading(title, subtitle, actions = "") {
  return `<div class="page-heading"><div><div class="eyebrow">LENLAB / QUẢN TRỊ VẬN HÀNH</div><h1>${e(title)}</h1><p class="subtitle">${e(subtitle)}</p></div><div class="actions">${actions}<button class="button" data-action="reload" title="Tải lại">${icon("refresh")}</button></div></div>`;
}
const empty = (text = "Chưa có dữ liệu để hiển thị") =>
  `<div class="empty">${icon("box")}<p>${e(text)}</p></div>`;
const pager = () =>
  `<div class="table-footer"><span>${number(total)} bản ghi · Trang ${page} / ${Math.max(1, Math.ceil(total / 50))}</span><div class="actions"><button class="button" data-action="prev" ${page <= 1 ? "disabled" : ""}>Trước</button><button class="button" data-action="next" ${page * 50 >= total ? "disabled" : ""}>Sau</button></div></div>`;
function search(placeholder = "Tìm trong trang hiện tại…") {
  return `<form id="search-form" class="search">${icon("search")}<input name="q" aria-label="Tìm kiếm" placeholder="${e(placeholder)}" value="${e(q)}"><button class="text-button">Tìm</button></form>`;
}
const thumb = (url, alt = "") =>
  imageUrl(url)
    ? `<img class="thumb" src="${e(imageUrl(url))}" alt="${e(alt)}" loading="lazy">`
    : `<span class="thumb" style="display:grid;place-items:center;color:#a5ad99">${icon("box")}</span>`;
function cover(row) {
  return (
    row.product_images?.find((x) => x.is_primary)?.url ||
    row.product_images?.[0]?.url
  );
}
function periodControl() {
  return `<form id="period-form" class="period">${icon("clock")}<input type="date" name="from" aria-label="Từ ngày" value="${period.from}" required><span>—</span><input type="date" name="to" aria-label="Đến ngày" value="${period.to}" required><button class="text-button">Áp dụng</button></form>`;
}
async function load() {
  if (!token) return login();
  const v = ++version;
  route = location.hash.replace("#/", "") || "dashboard";
  if (!titles[route]) route = "dashboard";
  document.querySelector("#crumb").textContent = titles[route];
  document
    .querySelectorAll(".nav-link")
    .forEach((a) => a.classList.toggle("active", a.dataset.route === route));
  const main = document.querySelector("#main");
  main.dataset.route = route;
  main.dataset.loading = "true";
  main.setAttribute("aria-busy", "true");
  main.innerHTML =
    heading(titles[route], "Đang tải dữ liệu từ hệ thống…") +
    `<div class="panel"><div class="loading"><div class="skeleton"></div><div class="skeleton"></div><div class="skeleton"></div></div></div>`;
  try {
    if (!Object.keys(metadata).length)
      metadata = await api("/admin/manage/metadata");
    let html;
    if (route === "dashboard") html = await dashboard();
    else if (route === "orders") html = await orderPage();
    else if (route === "inventory") html = await inventoryPage();
    else if (route === "customers") html = await customerPage();
    else if (route === "reviews") html = await reviewsPage();
    else if (route === "media") html = await mediaPage();
    else if (route === "customs") html = await customPage();
    else if (route === "audit") html = await auditPage();
    else if (route === "cases") html = await casesPage();
    else {
      resource =
        route === "content"
          ? contentTab
          : route === "products"
            ? productTab
            : route;
      html = await resourcePage();
    }
    if (v !== version) return;
    main.innerHTML =
      html +
      `<div class="footer-line">LENLAB · Dữ liệu đồng bộ với ứng dụng khách hàng</div>`;
    bindPage();
  } catch (error) {
    if (v === version && token)
      main.innerHTML =
        heading(titles[route], "Dữ liệu chưa sẵn sàng") +
        `<div class="panel">${failure(error)}</div>`;
  } finally {
    if (v === version) {
      main.dataset.loading = "false";
      main.setAttribute("aria-busy", "false");
    }
  }
}
async function dashboard() {
  const [stats, revenue, recent, stock] = await Promise.all([
    api("/admin/dashboard"),
    api("/admin/erp/revenue?" + new URLSearchParams(period)),
    api("/admin/erp/orders"),
    api("/admin/erp/inventory?low=true"),
  ]);
  revenueData = revenue;
  const metrics = [
    [
      "chart",
      "Doanh thu ghi nhận",
      money(revenue.recognizedRevenue),
      "Đơn được tạo trong khoảng đã chọn",
    ],
    [
      "orders",
      "Đơn hàng trong kỳ",
      number(revenue.orderCount),
      `${number(revenue.pending)} đơn đang xử lý`,
    ],
    [
      "box",
      "Sản phẩm đang bán",
      number(stats.totalProducts),
      `${number(stats.lowStock)} biến thể sắp hết hàng`,
    ],
    [
      "users",
      "Khách hàng",
      number(stats.totalCustomers),
      "Tài khoản khách hàng trong hệ thống",
    ],
  ];
  const max = Math.max(1, ...revenue.daily.map((x) => x.value));
  const points = revenue.daily
    .map(
      (d, i) =>
        `${(i / Math.max(1, revenue.daily.length - 1)) * 650},${178 - (d.value / max) * 154}`,
    )
    .join(" ");
  const statuses = Object.entries(revenue.statuses).sort((a, b) => b[1] - a[1]);
  return (
    heading(
      "Tổng quan vận hành",
      "Theo dõi hoạt động kinh doanh và những việc cần xử lý.",
      `${periodControl()}<button class="button" data-action="revenue-export">${icon("download")} Xuất báo cáo</button>`,
    ) +
    `<div class="stats">${metrics.map(([ico, title, value, hint]) => `<div class="stat"><div class="stat-top"><span>${title}</span><span class="stat-icon">${icon(ico)}</span></div><strong>${value}</strong><small><i class="dot"></i>${hint}</small></div>`).join("")}</div><div class="grid-two"><section class="panel" style="margin:0"><div class="panel-head"><div><h2>Doanh thu theo ngày</h2><p>${e(period.from)} — ${e(period.to)} · Theo ngày tạo đơn, múi giờ Việt Nam</p></div><span class="legend"><i></i>Ghi nhận</span></div><div class="panel-body"><div class="chart"><svg viewBox="0 0 650 200" preserveAspectRatio="none" role="img" aria-label="Biểu đồ doanh thu ghi nhận theo ngày"><defs><linearGradient id="area" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#9caf7c" stop-opacity=".23"/><stop offset="1" stop-color="#9caf7c" stop-opacity=".01"/></linearGradient></defs>${[25, 76, 127, 178].map((y) => `<line x1="0" y1="${y}" x2="650" y2="${y}" stroke="#edf0e8" stroke-dasharray="3 5"/>`).join("")}<polygon points="0,178 ${points} 650,178" fill="url(#area)"/><polyline points="${points}" fill="none" stroke="#78915c" stroke-width="2.5" vector-effect="non-scaling-stroke"/>${revenue.daily.map((d, i) => `<circle cx="${(i / Math.max(1, revenue.daily.length - 1)) * 650}" cy="${178 - (d.value / max) * 154}" r="4" fill="#78915c" opacity=".7"><title>${d.date}: ${money(d.value)}</title></circle>`).join("")}</svg></div><div class="chart-labels"><span>${period.from}</span><span>Đỉnh: ${money(max === 1 ? 0 : max)}</span><span>${period.to}</span></div></div></section><section class="panel" style="margin:0"><div class="panel-head"><div><h2>Tình trạng đơn hàng</h2><p>Phân bố đơn được tạo trong kỳ</p></div>${icon("orders")}</div><div class="panel-body">${statuses.length ? statuses.map(([s, n]) => `<div class="metric-line"><div><span>${e(label(s))}</span><div class="track"><div class="fill" style="width:${(n / Math.max(1, revenue.orderCount)) * 100}%"></div></div></div><strong>${number(n)}</strong></div>`).join("") : empty("Chưa có đơn hàng trong kỳ")}<div class="metric-line" style="border-top:1px solid var(--line);padding-top:15px"><span>Giá trị đơn chưa hủy</span><strong>${money(revenue.sales)}</strong></div><small>Ghi nhận gồm đơn đã thanh toán hoặc COD đã giao. Không phải báo cáo tiền ngân hàng thực thu hay lợi nhuận.</small></div></section></div><section class="panel"><div class="panel-head"><div><h2>Đơn hàng gần đây</h2><p>Cập nhật trực tiếp từ ứng dụng khách hàng</p></div><a class="text-button" href="#/orders">Xem tất cả →</a></div>${orderTable(recent.data.slice(0, 5))}</section><section class="panel"><div class="panel-head"><div><h2>Cần bổ sung tồn kho</h2><p>${number(stock.total)} biến thể còn dưới 5 sản phẩm</p></div><a class="text-button" href="#/inventory">Quản lý kho →</a></div>${inventoryTable(stock.data.slice(0, 4))}</section>`
  );
}
function orderTable(list) {
  return list.length
    ? `<div class="table-wrap"><table><thead><tr><th>Mã đơn hàng</th><th>Khách hàng</th><th>Ngày đặt</th><th>Giá trị</th><th>Trạng thái</th><th></th></tr></thead><tbody>${list.map((o) => `<tr><td><strong>#${e(o.order_code.replace("WOOL-", "").slice(0, 18))}</strong><small>${e(label(o.payment_method))}</small></td><td><strong>${e(o.recipient_name || o.users?.full_name)}</strong><small>${e(o.phone)}</small></td><td>${date(o.created_at)}</td><td><strong>${money(o.total_amount)}</strong></td><td>${tag(o.status)}</td><td><button class="text-button" data-action="order" data-id="${o.id}">Chi tiết →</button></td></tr>`).join("")}</tbody></table></div>`
    : empty("Không tìm thấy đơn hàng");
}
async function orderPage() {
  const result = await api(
    "/admin/erp/orders?" + new URLSearchParams({ page, status, q }),
  );
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Quản lý đơn hàng",
      "Xác nhận đơn, theo dõi giao hàng và tra cứu lịch sử.",
    ) +
    `<section class="panel"><div class="toolbar">${search("Tìm theo mã đơn hàng…")}<select id="order-status" aria-label="Lọc trạng thái"><option value="all">Tất cả trạng thái</option>${["pending", "confirmed", "processing", "shipping", "delivered", "cancelled"].map((s) => `<option value="${s}" ${s === status ? "selected" : ""}>${label(s)}</option>`).join("")}</select></div>${orderTable(rows)}${pager()}</section>`
  );
}
function inventoryTable(list) {
  return list.length
    ? `<div class="table-wrap"><table><thead><tr><th>Sản phẩm / biến thể</th><th>Mã SKU</th><th>Giá bán</th><th>Tồn khả dụng</th><th></th></tr></thead><tbody>${list.map((v) => `<tr><td><div class="product-cell">${thumb(cover(v.products || {}))}<div><strong>${e(v.products?.name)}</strong><small>${e(v.name)}</small></div></div></td><td>${e(v.sku || "—")}</td><td>${money(v.price)}</td><td><span class="stock-level ${v.stock === 0 ? "zero" : v.stock < 5 ? "low" : ""}">${number(v.stock)}</span> <small>${v.stock === 0 ? "Hết hàng" : v.stock < 5 ? "Sắp hết hàng" : "Có sẵn"}</small></td><td><button class="text-button" data-action="adjust" data-id="${v.id}">Điều chỉnh</button></td></tr>`).join("")}</tbody></table></div>`
    : empty("Không có biến thể phù hợp");
}
async function inventoryPage() {
  const history = stockTab === "movements";
  const result = await api(
    history
      ? `/admin/erp/movements?page=${page}`
      : "/admin/erp/inventory?" +
          new URLSearchParams({ page, q, low: lowOnly }),
  );
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Quản lý kho hàng",
      "Tồn khả dụng đã trừ số lượng giữ cho các đơn đang đặt.",
    ) +
    `<div class="tabs"><button class="tab ${history ? "" : "active"}" data-action="stock-tab" data-tab="inventory">Tồn kho hiện tại</button><button class="tab ${history ? "active" : ""}" data-action="stock-tab" data-tab="movements">Lịch sử biến động</button></div>${history ? '<div class="notice">Lịch sử ghi nhận từ khi chạy migration 007. Đơn hàng và hoàn tồn được ghi tự động; các thay đổi trước đó không có nhật ký.</div>' : ""}<section class="panel"><div class="toolbar">${history ? "<h3>Phiếu biến động tồn kho</h3>" : search("Tìm theo mã SKU…")}${history ? "" : `<label class="check"><input id="low-only" type="checkbox" ${lowOnly ? "checked" : ""}> Chỉ hàng sắp hết (&lt; 5)</label>`}</div>${history ? movementsTable(rows) : inventoryTable(rows)}${pager()}</section>`
  );
}
function movementsTable(list) {
  return list.length
    ? `<div class="table-wrap"><table><thead><tr><th>Thời gian</th><th>Sản phẩm</th><th>Thay đổi</th><th>Trước → Sau</th><th>Lý do</th><th>Người thực hiện</th></tr></thead><tbody>${list.map((m) => `<tr><td>${date(m.created_at)}</td><td><strong>${e(m.product_name)}</strong><small>${e(m.variant_name)} · ${e(m.sku)}</small></td><td><strong style="color:${m.quantity > 0 ? "#598368" : "#bd6d4b"}">${m.quantity > 0 ? "+" : ""}${number(m.quantity)}</strong></td><td>${m.before_stock} → ${m.after_stock}</td><td style="white-space:normal;min-width:200px">${e(m.reason)}</td><td>${e(m.users?.full_name || "Hệ thống / đơn hàng")}</td></tr>`).join("")}</tbody></table></div>`
    : empty("Chưa có biến động được ghi nhận");
}
async function customerPage() {
  const result = await api(
    "/admin/erp/customers?" + new URLSearchParams({ page, q }),
  );
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Khách hàng",
      "Thông tin khách hàng, địa chỉ và lịch sử mua hàng.",
    ) +
    `<section class="panel"><div class="toolbar">${search("Tìm tên, email hoặc số điện thoại…")}<small>Không hiển thị mật khẩu hoặc mã xác thực</small></div>${rows.length ? `<div class="table-wrap"><table><thead><tr><th>Khách hàng</th><th>Liên hệ</th><th>Ngày tham gia</th><th>Tài khoản</th><th></th></tr></thead><tbody>${rows.map((c) => `<tr><td><div class="person"><span class="avatar">${e(c.full_name?.slice(0, 1) || "?")}</span><strong>${e(c.full_name)}</strong></div></td><td>${e(c.email)}<small>${e(c.phone || "Chưa có SĐT")}</small></td><td>${date(c.created_at)}</td><td>${tag(c.status)}</td><td><button class="text-button" data-action="customer" data-id="${c.id}">Hồ sơ →</button></td></tr>`).join("")}</tbody></table></div>` : empty()}${pager()}</section>`
  );
}
async function reviewsPage() {
  const result = await api(`/admin/manage/reviews?page=${page}`);
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Đánh giá & chăm sóc khách hàng",
      "Giữ nguyên tiếng nói của khách hàng. Theo dõi và phản hồi từng trải nghiệm.",
    ) +
    `<div class="notice">Đánh giá đã xác minh mua hàng không thể xóa, sửa sao, sửa nội dung hoặc ẩn. Ghi chú và cờ cần CSKH chỉ hiển thị nội bộ.</div><section class="panel"><div class="toolbar">${search("Tìm đánh giá trong trang…")}<small>${number(total)} đánh giá</small></div></section><div class="reviews">${
      filterRows(rows, q)
        .map(
          (r) =>
            `<article class="review"><div class="review-head"><div class="person"><span class="avatar">${e(r.users?.full_name?.slice(0, 1) || "K")}</span><div><strong>${e(r.users?.full_name || "Khách hàng")}</strong><small>${date(r.created_at)}</small></div></div>${r.verified_purchase ? '<span class="tag active">✓ Đã mua hàng</span>' : '<span class="tag">Chưa xác minh</span>'}</div><div class="stars">${"★".repeat(r.rating)}${"☆".repeat(5 - r.rating)}</div><p class="review-text">${e(r.comment || "Khách không để lại nội dung.")}</p><div class="review-photos">${(
              r.photos || []
            )
              .filter(imageUrl)
              .map(
                (url) =>
                  `<a href="${e(imageUrl(url))}" target="_blank" rel="noreferrer"><img src="${e(imageUrl(url))}" alt="Ảnh đánh giá" loading="lazy"></a>`,
              )
              .join(
                "",
              )}</div>${r.admin_reply ? `<div class="reply"><strong>Phản hồi của LENLAB</strong><p>${e(r.admin_reply)}</p></div>` : ""}<div class="review-bottom"><div><strong style="font-size:11px">${e(r.products?.name)}</strong><small style="display:block;margin-top:5px">${e(r.orders?.order_code || "Chưa gắn đơn hàng")}</small></div><button class="button" data-action="review" data-id="${r.id}">Ghi chú / phản hồi</button></div></article>`,
        )
        .join("") || empty("Chưa có đánh giá phù hợp")
    }</div><section class="panel" style="margin-top:20px">${pager()}</section>`
  );
}
async function resourcePage() {
  const result = await api(`/admin/manage/${resource}?page=${page}`);
  rows = result.data;
  total = result.total;
  const def = metadata[resource];
  const tabs =
    route === "content"
      ? ["blogs", "blog-products", "faq", "banners"]
      : route === "products"
        ? ["products", "categories", "variants", "images", "files"]
        : [];
  return (
    heading(
      def.label,
      route === "products"
        ? "Danh mục, biến thể, giá bán, ảnh và tài liệu sản phẩm."
        : "Nội dung và chương trình được đồng bộ tới ứng dụng.",
      def.noCreate
        ? ""
        : `<button class="button primary" data-action="create">${icon("plus")} Thêm ${e(def.label.toLowerCase())}</button>`,
    ) +
    (tabs.length
      ? `<div class="tabs">${tabs.map((key) => `<button class="tab ${resource === key ? "active" : ""}" data-action="resource-tab" data-resource="${key}">${e(metadata[key].label)}</button>`).join("")}</div>`
      : "") +
    `<section class="panel"><div class="toolbar">${search()}<small>Dữ liệu thật · ${number(total)} bản ghi</small></div>${resourceTable(filterRows(rows, q))}${pager()}</section>`
  );
}
function resourceTable(list) {
  if (!list.length) return empty();
  const fields = Object.entries(metadata[resource].fields)
    .filter(
      ([key]) =>
        ![
          "description",
          "detail",
          "content",
          "storage_path",
          "cover_url",
        ].includes(key),
    )
    .slice(0, 5);
  return `<div class="table-wrap"><table><thead><tr>${fields.map(([, f]) => `<th>${e(f.label)}</th>`).join("")}<th></th></tr></thead><tbody>${list.map((r) => `<tr>${fields.map(([key, f]) => `<td>${cell(r, key, f)}</td>`).join("")}<td><div class="actions"><button class="text-button" data-action="edit" data-id="${r.id}">Chỉnh sửa</button>${metadata[resource].noDelete ? "" : `<button class="icon-button" data-action="delete" data-id="${r.id}" title="${resource === "products" ? "Ẩn sản phẩm" : "Xóa bản ghi"}" aria-label="${resource === "products" ? "Ẩn sản phẩm" : "Xóa bản ghi"}">${icon("close")}</button>`}</div></td></tr>`).join("")}</tbody></table></div>`;
}
function cell(r, key, f) {
  const v = r[key];
  if (key === "name" && resource === "products")
    return `<div class="product-cell">${thumb(cover(r))}<div><strong>${e(v)}</strong><small>${r.product_variants?.length || 0} biến thể · Tồn ${number(r.product_variants?.reduce((s, x) => s + x.stock, 0) || 0)}</small></div></div>`;
  if (f.type === "image") return thumb(v);
  if (f.type === "reference")
    return e(
      r.categories?.name || r.products?.name || String(v || "—").slice(0, 16),
    );
  if (f.type === "date") return date(v);
  if (f.type === "boolean") return tag(v ? "active" : "hidden");
  if (f.choices) return tag(v);
  if (f.type === "number")
    return /price|amount|discount_value|max_discount/.test(key)
      ? money(v)
      : number(v);
  return `<span title="${e(v)}">${e(Array.isArray(v) ? v.join(", ") : String(v ?? "—").slice(0, 75))}</span>`;
}
async function mediaPage() {
  if (mediaMode === "linked") return linkedMediaPage();
  const rawFiles = await api(
    "/admin/erp/media?" + new URLSearchParams({ bucket, prefix, page }),
  );
  const files = rawFiles.slice(0, 50);
  rows = files;
  return (
    heading(
      "Thư viện ảnh & video",
      "Quản lý ảnh công khai và tài liệu riêng tư trong Supabase Storage.",
      `<button class="button primary" data-action="upload-media">${icon("plus")} Tải tệp lên</button>`,
    ) +
    mediaTabs() +
    `<section class="panel"><div class="toolbar"><div class="actions"><select id="bucket" aria-label="Chọn kho tệp"><option value="lenlab-images" ${bucket === "lenlab-images" ? "selected" : ""}>Ảnh công khai</option><option value="lenlab-private" ${bucket === "lenlab-private" ? "selected" : ""}>Tệp riêng tư / video / PDF</option></select><button class="text-button" data-action="folder-up">← Thư mục cha</button></div><small>${e(prefix || "Thư mục gốc")} · ${files.length} mục</small></div><div class="media-grid">${files.map((f) => `<article class="media-card ${f.id ? "" : "folder"}">${!f.id ? `<button class="media-preview" data-action="folder" data-path="${e(f.path)}" aria-label="Mở thư mục ${e(f.name)}">${icon("folder")}</button>` : f.metadata?.mimetype?.startsWith("image/") ? `<img class="media-preview" src="${e(imageUrl(f.url))}" alt="${e(f.name)}" loading="lazy">` : f.metadata?.mimetype?.startsWith("video/") ? `<video class="media-preview" controls preload="metadata" src="${e(imageUrl(f.url))}"></video>` : `<div class="media-preview">${icon("content")}</div>`}<div class="media-caption"><strong>${e(f.name)}</strong><small>${f.id ? `${number((f.metadata?.size || 0) / 1024)} KB` : "Thư mục"}</small>${f.url ? `<a class="text-button" href="${e(imageUrl(f.url))}" target="_blank" rel="noreferrer">Mở tệp ↗</a><br><button class="file-action" data-action="copy-path" data-path="${e(f.path)}">Sao chép đường dẫn</button>` : ""}</div></article>`).join("")}</div>${files.length ? "" : empty("Thư mục chưa có tệp")}<div class="table-footer">Tệp riêng tư dùng liên kết tạm 5 phút. Tệp đã liên kết với sản phẩm được quản lý tại Sản phẩm → Ảnh / Tài liệu.</div></section>` +
    mediaPagination(rawFiles.length > 50)
  );
}
function mediaTabs() {
  return `<div class="tabs"><button class="tab ${mediaMode === "linked" ? "active" : ""}" data-action="media-tab" data-tab="linked">Ảnh sản phẩm đang dùng</button><button class="tab ${mediaMode === "storage" ? "active" : ""}" data-action="media-tab" data-tab="storage">Storage / Tệp đã tải lên</button></div>`;
}
function mediaPagination(more) {
  return `<div class="table-footer"><span>Trang ${page} · Tối đa 50 mục / trang</span><div class="actions"><button class="button" data-action="prev" ${page <= 1 ? "disabled" : ""}>Trước</button><button class="button" data-action="next" ${more ? "" : "disabled"}>Sau</button></div></div>`;
}
async function linkedMediaPage() {
  const result = await api(`/admin/manage/images?page=${page}`);
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Thư viện ảnh & video",
      "Ảnh hiện đang liên kết với sản phẩm trên ứng dụng.",
      `<button class="button primary" data-action="upload-media">${icon("plus")} Tải tệp lên</button>`,
    ) +
    mediaTabs() +
    `<section class="panel"><div class="media-grid">${rows.map((item) => `<article class="media-card"><img class="media-preview" src="${e(imageUrl(item.url))}" alt="${e(item.products?.name || "Ảnh sản phẩm")}" loading="lazy"><div class="media-caption"><strong>${e(item.products?.name || item.url)}</strong><small>${item.is_primary ? "Ảnh chính" : "Ảnh bổ sung"}</small><a class="text-button" href="${e(imageUrl(item.url))}" target="_blank" rel="noreferrer">Xem ảnh ↗</a></div></article>`).join("")}</div>${rows.length ? "" : empty("Chưa có ảnh sản phẩm")}${pager()}</section>`
  );
}
async function customPage() {
  rows = await api("/admin/manage/customs");
  return (
    heading(
      "Đơn đặt riêng",
      "Xem ảnh mẫu, báo giá và cập nhật tiến độ thực hiện.",
    ) +
    `<section class="panel"><div class="toolbar">${search()}<small>${number(rows.length)} yêu cầu gần nhất</small></div><div class="table-wrap"><table><thead><tr><th>Yêu cầu</th><th>Khách hàng</th><th>Giá báo</th><th>Trạng thái</th><th></th></tr></thead><tbody>${filterRows(
      rows,
      q,
    )
      .map(
        (c) =>
          `<tr><td><strong>${e(c.title)}</strong><small>${e(c.custom_code)}</small></td><td>${e(c.users?.full_name)}<small>${e(c.users?.email)}</small></td><td>${c.quoted_price ? money(c.quoted_price) : "Chưa báo giá"}</td><td>${tag(c.state)}</td><td><button class="text-button" data-action="custom" data-id="${c.id}">Xử lý →</button></td></tr>`,
      )
      .join("")}</tbody></table></div>${rows.length ? "" : empty()}</section>`
  );
}
async function auditPage() {
  const result = await api(`/admin/erp/audit?page=${page}`);
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Nhật ký hoạt động",
      "Tra cứu những thao tác quản trị đã được ghi nhận.",
    ) +
    `<section class="panel"><div class="table-wrap"><table><thead><tr><th>Thời gian</th><th>Người thực hiện</th><th>Hành động</th><th>Đối tượng</th><th>Mã tham chiếu</th></tr></thead><tbody>${rows.map((a) => `<tr><td>${date(a.created_at)}</td><td>${e(a.users?.full_name || "Hệ thống")}</td><td>${e(a.action)}</td><td>${e(a.entity_type)}</td><td>${e(a.entity_id || "—")}</td></tr>`).join("")}</tbody></table></div>${rows.length ? "" : empty("Chưa có hoạt động được ghi nhận")}${pager()}</section>`
  );
}
async function casesPage() {
  const result = await api(`/admin/erp/cases?page=${page}`);
  rows = result.data;
  total = result.total;
  return (
    heading(
      "Cần CSKH theo dõi",
      "Các ghi chú có cờ cần hỗ trợ và chưa được xử lý.",
    ) +
    `<section class="panel"><div class="panel-head"><h2>${number(total)} ghi chú đang mở</h2><span class="tag flagged">Nội bộ · Không hiển thị cho khách</span></div>${rows.length ? `<div class="table-wrap"><table><thead><tr><th>Ghi chú</th><th>Đối tượng</th><th>Người ghi nhận</th><th>Ngày ghi</th><th></th></tr></thead><tbody>${rows.map((n) => `<tr><td style="white-space:normal;max-width:380px;line-height:1.7">${e(n.body)}</td><td>${e({ review: "Đánh giá", order: "Đơn hàng", customer: "Khách hàng" }[n.entity_type])}<small>${e(n.entity_id.slice(0, 16))}</small></td><td>${e(n.author?.full_name)}</td><td>${date(n.created_at)}</td><td><button class="button" data-action="case" data-id="${n.id}">Xem / xử lý</button></td></tr>`).join("")}</tbody></table></div>` : empty("Không còn ghi chú cần theo dõi")}${pager()}</section>`
  );
}

function bindPage() {
  const sf = document.querySelector("#search-form");
  if (sf)
    sf.onsubmit = (event) => {
      event.preventDefault();
      q = new FormData(sf).get("q");
      page = 1;
      load();
    };
  const pf = document.querySelector("#period-form");
  if (pf)
    pf.onsubmit = (event) => {
      event.preventDefault();
      period = Object.fromEntries(new FormData(pf));
      load();
    };
  const os = document.querySelector("#order-status");
  if (os)
    os.onchange = () => {
      status = os.value;
      page = 1;
      load();
    };
  const lo = document.querySelector("#low-only");
  if (lo)
    lo.onchange = () => {
      lowOnly = lo.checked;
      page = 1;
      load();
    };
  const bs = document.querySelector("#bucket");
  if (bs)
    bs.onchange = () => {
      bucket = bs.value;
      prefix = "";
      page = 1;
      load();
    };
}
function modal(title, html) {
  dialogVersion++;
  document.querySelector("#dialog-content").innerHTML =
    `<div class="dialog-head"><h2>${e(title)}</h2><button class="icon-button" data-action="close" aria-label="Đóng">${icon("close")}</button></div><div class="dialog-body">${html}</div>`;
  if (!dialog.open) dialog.showModal();
  return dialogVersion;
}
function modalError(error) {
  const target =
    dialog.querySelector(".note-error") || dialog.querySelector(".dialog-body");
  target.innerHTML = `<p class="note-error">${e(error.message)}</p>`;
}
async function busy(button, fn) {
  if (button?.disabled) return;
  if (button) button.disabled = true;
  try {
    await fn();
  } catch (error) {
    if (dialog.open) modalError(error);
    else toast(error.message);
  } finally {
    if (button) button.disabled = false;
  }
}
async function orderDetail(id) {
  const v = modal("Chi tiết đơn hàng", "Đang tải…");
  const o = await api(`/admin/erp/orders/${id}`);
  if (v !== dialogVersion) return;
  const awaitingTransfer = o.payment_method === "bankTransfer" && o.payment_status !== "confirmed";
  const next = awaitingTransfer ? null : {
    pending: "processing",
    confirmed: "processing",
    processing: "shipping",
    shipping: "delivered",
  }[o.status];
  modal(
    `Đơn #${o.order_code.replace("WOOL-", "").slice(0, 18)}`,
    `${tag(o.status)}<div class="detail-grid"><div><small>Khách hàng</small><strong>${e(o.recipient_name)}<br>${e(o.phone)}</strong></div><div><small>Địa chỉ nhận hàng</small><strong>${e(o.address)}</strong></div><div><small>Ngày đặt</small><strong>${date(o.created_at)}</strong></div><div><small>Phương thức / trạng thái thanh toán</small><strong>${e(label(o.payment_method))} · ${e(label(o.payment_status))}</strong></div></div><div class="detail-items"><table><thead><tr><th>Sản phẩm</th><th>SL</th><th>Đơn giá</th></tr></thead><tbody>${(o.order_items || []).map((i) => `<tr><td>${e(i.products?.name)}<small>${e(i.variant)}</small></td><td>${i.quantity}</td><td>${money(i.unit_price)}</td></tr>`).join("")}</tbody></table></div><div class="metric-line"><span>Tạm tính</span><strong>${money(o.subtotal)}</strong></div><div class="metric-line"><span>Vận chuyển</span><strong>${money(o.shipping_fee)}</strong></div><div class="metric-line"><span>Giảm giá ${e(o.voucher_code || "")}</span><strong>−${money(o.discount)}</strong></div><div class="metric-line"><strong>Tổng đơn hàng</strong><strong>${money(o.total_amount)}</strong></div>${o.note ? `<div class="notice">Ghi chú khách: ${e(o.note)}</div>` : ""}<div class="actions">${next ? `<button class="button primary" id="advance-order">${next === "processing" ? "Xác nhận & chuẩn bị hàng" : next === "shipping" ? "Chuyển sang đang giao" : "Xác nhận đã giao"}</button>` : ""}<button class="button" id="order-notes">Ghi chú nội bộ</button></div><div class="note-error" role="alert"></div>`,
  );
  if (next)
    dialog.querySelector("#advance-order").onclick = (event) =>
      busy(event.currentTarget, async () => {
        await api(`/admin/erp/orders/${o.id}/status`, {
          method: "PATCH",
          body: { status: next, expectedStatus: o.status },
        });
        dialog.close();
        toast("Đã cập nhật đơn hàng. Ứng dụng khách sẽ thấy trạng thái mới.");
        await load();
      });
  dialog.querySelector("#order-notes").onclick = () =>
    notesDialog("order", o.id, "Ghi chú đơn hàng");
}
async function notesMarkup(type, id) {
  try {
    const notes = await api(`/admin/erp/notes/${type}/${id}`);
    return notes.length
      ? notes
          .map(
            (n) =>
              `<article class="note ${n.flagged && n.status === "open" ? "flagged" : ""}"><div class="actions">${tag(n.status)}${n.flagged ? '<span class="tag flagged">Cần CSKH</span>' : ""}</div><p>${e(n.body)}</p><small>${e(n.author?.full_name || "Quản trị viên")} · ${date(n.created_at)}</small>${n.status === "open" ? ` <button class="text-button" data-action="resolve-note" data-id="${n.id}">Đã xử lý</button>` : ""}</article>`,
          )
          .join("")
      : "<small>Chưa có ghi chú nội bộ.</small>";
  } catch (error) {
    return `<div class="notice">${e(error.message)}</div>`;
  }
}
async function notesDialog(type, id, title) {
  const v = modal(title, "Đang tải ghi chú…");
  const html = await notesMarkup(type, id);
  if (v !== dialogVersion) return;
  modal(
    title,
    `<div id="notes-list">${html}</div><form id="note-form"><h3 class="section-label">Thêm ghi chú nội bộ</h3><label class="field">Nội dung<textarea name="body" rows="4" maxlength="4000" required></textarea></label><label class="check"><input type="checkbox" name="flagged"> Đánh dấu cần CSKH theo dõi</label><div class="note-error" role="alert"></div><button class="button primary">Lưu ghi chú</button></form>`,
  );
  bindNoteForm(type, id);
}
function bindNoteForm(type, id) {
  const form = dialog.querySelector("#note-form");
  if (!form) return;
  form.onsubmit = (event) => {
    event.preventDefault();
    busy(form.querySelector("button"), async () => {
      const f = new FormData(form);
      await api(`/admin/erp/notes/${type}/${id}`, {
        method: "POST",
        body: { body: f.get("body"), flagged: f.has("flagged") },
      });
      form.reset();
      dialog.querySelector("#notes-list").innerHTML = await notesMarkup(
        type,
        id,
      );
      toast("Đã lưu ghi chú nội bộ.");
    });
  };
}
async function customerDetail(id) {
  const v = modal("Hồ sơ khách hàng", "Đang tải…");
  const [c, orders] = await Promise.all([
    api(`/admin/erp/customers/${id}`),
    api(`/admin/users/${id}/orders`),
  ]);
  if (v !== dialogVersion) return;
  modal(
    c.full_name,
    `<div class="detail-grid"><div><small>Email</small><strong>${e(c.email)}</strong></div><div><small>Số điện thoại</small><strong>${e(c.phone || "Chưa có")}</strong></div><div><small>Ngày sinh / giới tính</small><strong>${e(c.birthday || "Chưa có")} / ${e(c.gender || "Chưa có")}</strong></div><div><small>Trạng thái</small><strong>${tag(c.status)}</strong></div></div><h3 class="section-label">Địa chỉ đã lưu</h3>${c.addresses.map((a) => `<div class="note"><strong>${e(a.recipient_name)} ${a.is_default ? "· Mặc định" : ""}</strong><p>${e([a.address_detail, a.ward, a.district, a.province].filter(Boolean).join(", "))}</p><small>${e(a.phone)}</small></div>`).join("") || "<small>Chưa lưu địa chỉ.</small>"}<h3 class="section-label">Lịch sử mua hàng (${orders.length})</h3>${orders.map((o) => `<div class="metric-line"><span>${e(o.order_code.slice(0, 20))}<small style="display:block;margin-top:5px">${date(o.created_at)}</small></span><span>${money(o.total_amount)} ${tag(o.status)}</span></div>`).join("") || "<small>Chưa có đơn hàng.</small>"}<div class="actions" style="margin-top:22px"><button class="button ${c.status === "active" ? "danger" : ""}" id="lock-user">${c.status === "active" ? "Khóa tài khoản" : "Mở khóa tài khoản"}</button><button class="button" id="customer-notes">Ghi chú CSKH</button></div><div class="note-error"></div>`,
  );
  dialog.querySelector("#lock-user").onclick = (event) =>
    busy(event.currentTarget, async () => {
      await api(`/admin/users/${id}/status`, {
        method: "PATCH",
        body: { status: c.status === "active" ? "inactive" : "active" },
      });
      dialog.close();
      toast("Đã cập nhật trạng thái tài khoản.");
      load();
    });
  dialog.querySelector("#customer-notes").onclick = () =>
    notesDialog("customer", id, `CSKH · ${c.full_name}`);
}
async function reviewDetail(id) {
  const r = rows.find((x) => x.id === id);
  const v = modal("Theo dõi đánh giá", "Đang tải…");
  const notes = await notesMarkup("review", id);
  if (v !== dialogVersion) return;
  modal(
    "Theo dõi đánh giá",
    `<div class="person"><span class="avatar">${e(r.users?.full_name?.slice(0, 1) || "K")}</span><div><strong>${e(r.users?.full_name)}</strong><small>${e(r.products?.name)}</small></div>${r.verified_purchase ? '<span class="tag active">✓ Đã mua hàng</span>' : ""}</div><div class="stars">${"★".repeat(r.rating)}</div><p class="review-text">${e(r.comment)}</p><div class="notice">Đánh giá của khách được giữ nguyên. Phản hồi bên dưới hiển thị công khai; ghi chú CSKH chỉ hiển thị nội bộ.</div><form id="reply-form"><label class="field">Phản hồi công khai từ shop<textarea name="admin_reply" rows="3" maxlength="4000">${e(r.admin_reply || "")}</textarea></label><button class="button">Lưu phản hồi công khai</button></form><h3 class="section-label">Theo dõi nội bộ</h3><div id="notes-list">${notes}</div><form id="note-form"><label class="field" style="margin-top:15px">Ghi chú CSKH<textarea name="body" rows="3" maxlength="4000" required placeholder="Vấn đề cần hỗ trợ, hướng giải quyết…"></textarea></label><label class="check"><input type="checkbox" name="flagged" checked> Đánh dấu cần CSKH theo dõi</label><button class="button primary">Lưu ghi chú nội bộ</button></form><div class="note-error" role="alert"></div>`,
  );
  dialog.querySelector("#reply-form").onsubmit = (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    busy(form.querySelector("button"), async () => {
      await api(`/admin/manage/reviews/${id}`, {
        method: "PATCH",
        body: { admin_reply: new FormData(form).get("admin_reply") },
      });
      toast("Đã lưu phản hồi công khai.");
      load();
    });
  };
  bindNoteForm("review", id);
}
async function adjustStock(id) {
  let v = rows.find((x) => x.id === id);
  if (!v) {
    const result = await api("/admin/erp/inventory?low=true");
    v = result.data.find((x) => x.id === id);
  }
  if (!v) throw Error("Hãy mở Kho hàng để điều chỉnh biến thể.");
  modal(
    "Điều chỉnh tồn kho",
    `<div class="product-cell">${thumb(cover(v.products || {}))}<div><strong>${e(v.products?.name)}</strong><small>${e(v.name)} · ${e(v.sku)}</small></div></div><div class="notice" style="margin-top:20px">Tồn hiện tại: <strong>${number(v.stock)}</strong>. Nhập số dương để nhập kho, số âm để xuất/điều chỉnh giảm. Mọi thay đổi đều lưu lý do và người thực hiện.</div><form id="stock-form"><label class="field">Số lượng thay đổi<input type="number" name="delta" step="1" required placeholder="Ví dụ: 20 hoặc -2"></label><label class="field">Lý do<textarea name="reason" rows="3" minlength="3" maxlength="1000" required placeholder="Nhập hàng mới, hư hỏng, kiểm kê…"></textarea></label><div class="note-error"></div><button class="button primary">Xác nhận điều chỉnh</button></form>`,
  );
  dialog.querySelector("#stock-form").onsubmit = (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    busy(form.querySelector("button"), async () => {
      const f = new FormData(form);
      const delta = Number(f.get("delta"));
      if (!Number.isInteger(delta) || !delta)
        throw Error("Số lượng phải là số nguyên khác 0.");
      await api(`/admin/erp/inventory/${id}/adjust`, {
        method: "POST",
        body: { delta, expectedStock: v.stock, reason: f.get("reason") },
      });
      dialog.close();
      toast("Đã cập nhật tồn kho và lưu phiếu biến động.");
      load();
    });
  };
}
async function allReferences(name) {
  let all = [];
  for (let p = 1; ; p++) {
    const result = await api(`/admin/manage/${name}?page=${p}`);
    all.push(...result.data);
    if (all.length >= result.total || !result.data.length) break;
  }
  return all;
}
async function editResource(id) {
  const editing = !!id,
    row = rows.find((x) => x.id === id) || {},
    def = metadata[resource],
    target = resource;
  const ver = modal(
    `${editing ? "Chỉnh sửa" : "Thêm"} ${def.label.toLowerCase()}`,
    "Đang chuẩn bị biểu mẫu…",
  );
  const refs = {};
  await Promise.all(
    [
      ...new Set(
        Object.values(def.fields)
          .map((f) => f.reference)
          .filter(Boolean),
      ),
    ].map(async (name) => {
      refs[name] = await allReferences(name);
    }),
  );
  if (ver !== dialogVersion) return;
  const fields = Object.entries(def.fields)
    .map(([key, f]) => {
      let value = row[key];
      if (key === "cover_url" && editing) value = cover(row) || "";
      if (key === "stock" && editing && resource === "products")
        value =
          row.product_variants?.find((v) => v.name === "Tiêu chuẩn")?.stock ??
          0;
      if (key === "sku" && editing && resource === "products")
        value =
          row.product_variants?.find((v) => v.name === "Tiêu chuẩn")?.sku ?? "";
      const disabled = editing && key === "stock";
      const required = f.required ? "required" : "";
      const name = `name="${key}" ${required} ${disabled ? "disabled" : ""}`;
      let control;
      if (f.type === "reference")
        control = `<select ${name}><option value="">— Chọn ${e(f.label.toLowerCase())} —</option>${refs[f.reference].map((ref) => `<option value="${ref.id}" ${value === ref.id ? "selected" : ""}>${e(ref.name || ref.title || ref.code || ref.id)}</option>`).join("")}</select>`;
      else if (f.choices)
        control = `<select ${name}>${!f.required ? '<option value="">— Mặc định —</option>' : ""}${f.choices.map((c) => `<option value="${c}" ${value === c ? "selected" : ""}>${e(label(c))}</option>`).join("")}</select>`;
      else if (f.type === "boolean")
        control = `<select ${name}><option value="true" ${value === true ? "selected" : ""}>Có</option><option value="false" ${value === false ? "selected" : ""}>Không</option></select>`;
      else if (f.type === "long")
        control = `<textarea ${name} rows="4">${e(value || "")}</textarea>`;
      else if (f.type === "date")
        control = `<input type="datetime-local" ${name} value="${value ? new Date(new Date(value).getTime() - new Date(value).getTimezoneOffset() * 60000).toISOString().slice(0, 16) : ""}">`;
      else if (["image", "file"].includes(f.type))
        control = `<input ${name} value="${e(value || "")}" placeholder="${f.type === "image" ? "https://…" : "Đường dẫn tệp riêng tư"}"><div class="attach">Tải ${f.type === "image" ? "ảnh (JPG / PNG / WebP, tối đa 5 MB)" : "PDF / MP4 (tối đa 50 MB)"}<input type="file" data-upload-field="${key}" data-purpose="${f.type === "file" ? "digital" : "catalog"}" accept="${f.type === "file" ? ".pdf,.mp4" : ".jpg,.jpeg,.png,.webp"}"><small class="upload-status"></small></div>`;
      else
        control = `<input type="${f.type === "number" ? "number" : "text"}" ${name} value="${e(f.type === "list" ? (value || []).join(", ") : (value ?? ""))}" ${f.type === "number" ? 'min="0" step="any"' : ""}>`;
      return `<label class="field ${["long", "image", "file"].includes(f.type) ? "wide" : ""}">${e(f.label)}${f.required ? " *" : ""}${control}${disabled ? "<small>Thay đổi tồn kho tại mục Kho hàng để lưu lý do kiểm kê.</small>" : ""}</label>`;
    })
    .join("");
  modal(
    `${editing ? "Chỉnh sửa" : "Thêm"} ${def.label.toLowerCase()}`,
    `<form id="resource-form"><div class="form-grid">${fields}</div><div class="note-error" role="alert"></div><div class="actions"><button class="button primary" type="submit">Lưu thay đổi</button><button class="button" type="button" data-action="close">Hủy</button></div></form>`,
  );
  const form = dialog.querySelector("#resource-form");
  const initialValues = new Map(
    Array.from(form.elements)
      .filter((el) => el.name)
      .map((el) => [el.name, el.value]),
  );
  let uploading = 0;
  form.querySelectorAll("[data-upload-field]").forEach(
    (input) =>
      (input.onchange = async () => {
        const file = input.files[0];
        if (!file) return;
        const save = form.querySelector("[type=submit]");
        uploading++;
        save.disabled = true;
        const note = input.nextElementSibling;
        note.textContent = "Đang tải lên…";
        try {
          const result = await uploadFile(file, input.dataset.purpose);
          form.elements[input.dataset.uploadField].value = result.url;
          note.textContent = "Đã tải lên. Nhấn Lưu để liên kết tệp.";
        } catch (error) {
          note.textContent = error.message;
        } finally {
          uploading--;
          save.disabled = uploading > 0;
        }
      }),
  );
  form.onsubmit = (event) => {
    event.preventDefault();
    if (uploading) return;
    busy(form.querySelector("[type=submit]"), async () => {
      const data = {};
      for (const [key, f] of Object.entries(def.fields)) {
        const el = form.elements[key];
        if (!el || el.disabled) continue;
        const value = el.value;
        if (editing && value === initialValues.get(key)) continue;
        if (!value && !f.required) {
          if (editing) data[key] = null;
          continue;
        }
        let converted =
          f.type === "number"
            ? Number(value)
            : f.type === "boolean"
              ? value === "true"
              : f.type === "list"
                ? value
                    .split(",")
                    .map((x) => x.trim())
                    .filter(Boolean)
                : f.type === "date"
                  ? new Date(value).toISOString()
                  : value;
        data[key] = converted;
      }
      if (!Object.keys(data).length) {
        toast("Không có thay đổi.");
        dialog.close();
        return;
      }
      await api(`/admin/manage/${target}${id ? "/" + id : ""}`, {
        method: editing ? "PATCH" : "POST",
        body: data,
      });
      dialog.close();
      toast("Đã lưu và đồng bộ dữ liệu.");
      load();
    });
  };
}
async function uploadFile(file, purpose) {
  const max = purpose === "digital" ? 50 * 1024 * 1024 : 5 * 1024 * 1024;
  if (file.size > max) throw Error(`Tệp vượt quá ${max / 1024 / 1024} MB.`);
  const mime =
    file.type ||
    {
      pdf: "application/pdf",
      mp4: "video/mp4",
      png: "image/png",
      jpg: "image/jpeg",
      jpeg: "image/jpeg",
      webp: "image/webp",
    }[file.name.split(".").pop().toLowerCase()];
  const data = await new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(",")[1]);
    reader.onerror = () => reject(Error("Không đọc được tệp."));
    reader.readAsDataURL(file);
  });
  return api("/media", {
    method: "POST",
    body: { purpose, mime, name: file.name, data },
  });
}
function uploadMedia() {
  modal(
    "Tải ảnh / tài liệu lên",
    `<form id="media-form"><label class="field">Mục đích<select name="purpose"><option value="catalog">Ảnh sản phẩm / nội dung</option><option value="digital">Tài liệu PDF / video MP4 riêng tư</option></select></label><label class="field">Chọn tệp<input type="file" name="file" required accept=".jpg,.jpeg,.png,.webp,.pdf,.mp4"></label><p class="subtitle">Ảnh tối đa 5 MB; PDF/video tối đa 50 MB. Sau khi tải, liên kết tệp vào sản phẩm hoặc nội dung tương ứng.</p><div class="note-error"></div><button class="button primary">Tải lên</button></form>`,
  );
  dialog.querySelector("#media-form").onsubmit = (event) => {
    event.preventDefault();
    const form = event.currentTarget;
    busy(form.querySelector("button"), async () => {
      const f = new FormData(form);
      const result = await uploadFile(f.get("file"), f.get("purpose"));
      bucket =
        f.get("purpose") === "digital" ? "lenlab-private" : "lenlab-images";
      prefix = result.path.split("/").slice(0, -1).join("/");
      mediaMode = "storage";
      page = 1;
      dialog.close();
      toast("Tệp đã được lưu trong Storage.");
      load();
    });
  };
}
function customDetail(id) {
  const c = rows.find((x) => x.id === id);
  modal(
    "Yêu cầu đặt riêng",
    `<h3>${e(c.title)}</h3><p class="review-text">${e(c.description)}</p>${imageUrl(c.image) ? `<a href="${e(imageUrl(c.image))}" target="_blank" rel="noreferrer"><img src="${e(imageUrl(c.image))}" style="max-width:100%;max-height:220px;border-radius:7px" alt="Ảnh mẫu"></a>` : ""}<div class="metric-line">${tag(c.state)}<strong>${c.quoted_price ? money(c.quoted_price) : "Chưa báo giá"}</strong></div>${["waiting", "quoted"].includes(c.state) ? `<form id="quote-form"><label class="field">Giá báo (VND)<input name="price" type="number" min="1" value="${c.quoted_price || ""}" required></label><label class="field">Ghi chú cho khách<textarea name="note" rows="3">${e(c.customer_note || "")}</textarea></label><button class="button primary">Gửi báo giá</button></form>` : ""}${["accepted", "in_progress"].includes(c.state) ? `<button class="button primary" id="progress-custom">${c.state === "accepted" ? "Bắt đầu thực hiện" : "Đánh dấu hoàn thành"}</button>` : ""}<div class="note-error"></div>`,
  );
  const form = dialog.querySelector("#quote-form");
  if (form)
    form.onsubmit = (event) => {
      event.preventDefault();
      busy(form.querySelector("button"), async () => {
        const f = new FormData(form);
        await api(`/custom-orders/${id}/quote`, {
          method: "PATCH",
          body: { price: Number(f.get("price")), note: f.get("note") },
        });
        dialog.close();
        toast("Đã gửi báo giá tới khách hàng.");
        load();
      });
    };
  const progress = dialog.querySelector("#progress-custom");
  if (progress)
    progress.onclick = () =>
      busy(progress, async () => {
        await api(`/admin/manage/customs/${id}/progress`, {
          method: "PATCH",
          body: { state: c.state === "accepted" ? "in_progress" : "completed" },
        });
        dialog.close();
        toast("Đã cập nhật tiến độ.");
        load();
      });
}
function exportRevenue() {
  if (!revenueData) return;
  const rows = [
    ["Ngày tạo đơn", "Doanh thu ghi nhận VND", "Đơn được ghi nhận"],
    ...revenueData.daily.map((x) => [x.date, x.value, x.orders]),
  ];
  const url = URL.createObjectURL(
    new Blob([csv(rows)], { type: "text/csv;charset=utf-8" }),
  );
  const a = document.createElement("a");
  a.href = url;
  a.download = `LENLAB-doanh-thu-${period.from}-${period.to}.csv`;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 5000);
}
document.addEventListener("click", (event) => {
  const button = event.target.closest("[data-action]");
  if (!button) return;
  const action = button.dataset.action;
  const handlers = {
    "media-tab": () => {
      mediaMode = button.dataset.tab;
      page = 1;
      load();
    },
    case: () => {
      const n = rows.find((x) => x.id === button.dataset.id);
      return notesDialog(n.entity_type, n.entity_id, "Ghi chú CSKH");
    },
    logout,
    menu: () => document.querySelector(".shell").classList.toggle("menu-open"),
    reload: load,
    close: () => {
      dialogVersion++;
      dialog.close();
    },
    prev: () => {
      page--;
      load();
    },
    next: () => {
      page++;
      load();
    },
    "stock-tab": () => {
      stockTab = button.dataset.tab;
      page = 1;
      q = "";
      load();
    },
    "resource-tab": () => {
      const key = button.dataset.resource;
      if (route === "content") contentTab = key;
      else {
        resource = key;
        route = "products";
      }
      page = 1;
      q = "";
      loadResourceTab(key);
    },
    create: () => editResource(),
    edit: () => editResource(button.dataset.id),
    order: () => orderDetail(button.dataset.id),
    customer: () => customerDetail(button.dataset.id),
    review: () => reviewDetail(button.dataset.id),
    adjust: () => adjustStock(button.dataset.id),
    custom: () => customDetail(button.dataset.id),
    "upload-media": uploadMedia,
    folder: () => {
      prefix = button.dataset.path;
      page = 1;
      load();
    },
    "folder-up": () => {
      prefix = prefix.split("/").slice(0, -1).join("/");
      page = 1;
      load();
    },
    "copy-path": async () => {
      await navigator.clipboard.writeText(button.dataset.path);
      toast("Đã sao chép đường dẫn tệp.");
    },
    "revenue-export": exportRevenue,
    "resolve-note": async () => {
      await api(`/admin/erp/notes/${button.dataset.id}/resolve`, {
        method: "PATCH",
        body: {},
      });
      button.closest(".note").querySelector(".tag").textContent = "Đã xử lý";
      button.remove();
      toast("Đã đánh dấu xử lý.");
    },
    delete: () => deleteResource(button.dataset.id),
  };
  if (handlers[action])
    Promise.resolve()
      .then(handlers[action])
      .catch((error) =>
        dialog.open ? modalError(error) : toast(error.message),
      );
});
async function loadResourceTab(key) {
  if (route === "content") contentTab = key;
  else productTab = key;
  await load();
}
function deleteResource(id) {
  const target = resource;
  modal(
    target === "products" ? "Ẩn sản phẩm" : "Xóa bản ghi",
    `<p class="review-text">${target === "products" ? "Sản phẩm sẽ được ẩn khỏi ứng dụng. Lịch sử đơn hàng được giữ lại." : "Bản ghi sẽ được xóa. Hệ thống sẽ chặn nếu bản ghi đang được tham chiếu."}</p><div class="actions"><button class="button danger" id="confirm-delete">Xác nhận ${target === "products" ? "ẩn" : "xóa"}</button><button class="button" data-action="close">Hủy</button></div><div class="note-error"></div>`,
  );
  dialog.querySelector("#confirm-delete").onclick = (event) =>
    busy(event.currentTarget, async () => {
      await api(`/admin/manage/${target}/${id}`, { method: "DELETE" });
      dialog.close();
      toast(target === "products" ? "Đã ẩn sản phẩm." : "Đã xóa bản ghi.");
      load();
    });
}
window.addEventListener("hashchange", () => {
  page = 1;
  q = "";
  resource = "products";
  stockTab = "inventory";
  document.querySelector(".shell")?.classList.remove("menu-open");
  if (token) load();
});
dialog.addEventListener("cancel", () => {
  dialogVersion++;
});
if (token && user) {
  shell();
  load();
} else login();
