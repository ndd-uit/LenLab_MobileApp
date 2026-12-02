import http from "node:http";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import path from "node:path";
const root = path.resolve(fileURLToPath(new URL("./public/", import.meta.url)));
const catalogAssets = fileURLToPath(
  new URL(
    "../packages/lenlab_shared/assets/figma/",
    import.meta.url,
  ),
);
const upstream = new URL(
  process.env.LENLAB_API_ORIGIN || "http://127.0.0.1:3000",
);
const port = Number(process.env.PORT || 4173);
const mime = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".svg": "image/svg+xml",
};
const server = http.createServer(async (req, res) => {
  if (req.url === "/api" || req.url?.startsWith("/api/")) {
    const headers = { ...req.headers, host: upstream.host };
    delete headers.connection;
    const proxy = http.request(
      {
        hostname: upstream.hostname,
        port: upstream.port || 80,
        path: req.url,
        method: req.method,
        headers,
      },
      (response) => {
        res.writeHead(response.statusCode || 502, {
          ...response.headers,
          "Cache-Control": "no-store",
        });
        response.pipe(res);
      },
    );
    proxy.setTimeout(60000, () => proxy.destroy());
    proxy.on("error", () => {
      if (!res.headersSent)
        res.writeHead(502, { "Content-Type": "application/json" });
      res.end(
        JSON.stringify({
          error: { message: "Backend chưa chạy tại cổng 3000." },
        }),
      );
    });
    req.on("aborted", () => proxy.destroy());
    req.pipe(proxy);
    return;
  }
  if (!["GET", "HEAD"].includes(req.method)) {
    res.writeHead(405);
    res.end();
    return;
  }
  try {
    const url = new URL(req.url, "http://localhost");
    const pathname = decodeURIComponent(
      url.pathname === "/" ? "/index.html" : url.pathname,
    );
    const isCatalog = /^\/catalog-assets\/[\w-]+\.(png|jpe?g|webp)$/i.test(
      pathname,
    );
    const filename = isCatalog
      ? path.join(catalogAssets, path.basename(pathname))
      : path.resolve(root, `.${pathname}`);
    if (!isCatalog && !filename.startsWith(root + path.sep)) {
      res.writeHead(403);
      res.end();
      return;
    }
    const data = await readFile(filename);
    res.writeHead(200, {
      "Content-Type":
        {
          ".png": "image/png",
          ".jpg": "image/jpeg",
          ".jpeg": "image/jpeg",
          ".webp": "image/webp",
        }[path.extname(filename)] ||
        mime[path.extname(filename)] ||
        "application/octet-stream",
      "Cache-Control": "no-cache",
      "X-Content-Type-Options": "nosniff",
      "Referrer-Policy": "no-referrer",
      "Content-Security-Policy":
        "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' https: blob: data:; media-src 'self' https: blob:; connect-src 'self' https:; frame-ancestors 'none'; base-uri 'self'; form-action 'self'",
    });
    res.end(req.method === "HEAD" ? undefined : data);
  } catch {
    res.writeHead(404);
    res.end("Không tìm thấy trang");
  }
});
server.listen(port, "127.0.0.1", () =>
  console.log(`LENLAB ERP: http://localhost:${port}`),
);
