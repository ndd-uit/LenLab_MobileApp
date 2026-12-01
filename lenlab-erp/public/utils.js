export const money = (n) =>
  new Intl.NumberFormat("vi-VN", {
    style: "currency",
    currency: "VND",
    maximumFractionDigits: 0,
  }).format(Number(n) || 0);
export const number = (n) =>
  new Intl.NumberFormat("vi-VN", { maximumFractionDigits: 0 }).format(
    Number(n) || 0,
  );
export const date = (n) =>
  n
    ? new Intl.DateTimeFormat("vi-VN", {
        dateStyle: "medium",
        timeStyle: "short",
        timeZone: "Asia/Ho_Chi_Minh",
      }).format(new Date(n))
    : "—";
export const escape = (s) =>
  String(s ?? "").replace(
    /[&<>"']/g,
    (c) =>
      ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[
        c
      ],
  );
export const statusNames = {
  pending: "Chờ xác nhận",
  confirmed: "Đã xác nhận",
  processing: "Đang chuẩn bị",
  shipping: "Đang giao",
  delivered: "Đã giao",
  completed: "Hoàn thành",
  cancelled: "Đã hủy",
  active: "Đang hoạt động",
  inactive: "Đã khóa",
  hidden: "Đã ẩn",
  paid: "Đã thanh toán",
  cod: "Thu hộ COD",
  bankTransfer: "Chuyển khoản",
  waiting: "Chờ báo giá",
  quoted: "Đã báo giá",
  accepted: "Đã đồng ý",
  in_progress: "Đang thực hiện",
  rejected: "Đã từ chối",
  open: "Cần xử lý",
  resolved: "Đã xử lý",
  public: "Công khai",
  draft: "Bản nháp",
  published: "Đã xuất bản",
  physical: "Sản phẩm vật lý",
  digital: "Sản phẩm số",
  percent: "Phần trăm",
  fixed: "Giảm số tiền",
  vnpay: "VNPay (cũ)",
};
export const label = (s) => statusNames[s] || s || "—";
export const imageUrl = (url) => {
  if (typeof url === "string" && /^[\w-]+\.(png|jpe?g|webp)$/i.test(url))
    return "/catalog-assets/" + encodeURIComponent(url);
  try {
    const u = new URL(url);
    return u.protocol === "https:" ? u.href : "";
  } catch {
    return "";
  }
};
export function csv(rows) {
  return (
    "\uFEFF" +
    rows
      .map((row) =>
        row
          .map((value) => {
            let s = String(value ?? "");
            if (/^[=+\-@\t\r]/.test(s)) s = "'" + s;
            return '"' + s.replaceAll('"', '""') + '"';
          })
          .join(","),
      )
      .join("\r\n")
  );
}
export function filterRows(rows, query) {
  const q = query.trim().toLocaleLowerCase("vi");
  return q
    ? rows.filter((row) =>
        JSON.stringify(row).toLocaleLowerCase("vi").includes(q),
      )
    : rows;
}
