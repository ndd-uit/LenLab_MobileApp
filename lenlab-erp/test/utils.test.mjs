import { test } from "node:test";
import assert from "node:assert/strict";
import { escape, imageUrl, csv, filterRows } from "../public/utils.js";
test("customer text is escaped before HTML rendering", () =>
  assert.equal(
    escape('<img src=x onerror="alert(1)">'),
    "&lt;img src=x onerror=&quot;alert(1)&quot;&gt;",
  ));
test("media URLs reject executable and non-HTTPS schemes", () => {
  assert.equal(imageUrl("javascript:alert(1)"), "");
  assert.equal(imageUrl("data:text/html,test"), "");
  assert.equal(
    imageUrl("https://example.com/a.png"),
    "https://example.com/a.png",
  );
});
test("CSV protects spreadsheet formulas and quotes", () => {
  assert.equal(
    csv([["=CMD()", 'a"b', "-1"]]),
    '\uFEFF"\'=CMD()","a""b","\'-1"',
  );
});
test("legacy catalog images resolve only simple safe filenames", () => {
  assert.equal(imageUrl("0c261.png"), "/catalog-assets/0c261.png");
  assert.equal(imageUrl("../../.env"), "");
  assert.equal(imageUrl("folder\\evil.png"), "");
});
test("local search handles accents, empty and no results", () => {
  const rows = [{ name: "Đồng Khánh Huy" }, { name: "LENLAB" }];
  assert.equal(filterRows(rows, "khánh").length, 1);
  assert.equal(filterRows(rows, "").length, 2);
  assert.equal(filterRows(rows, "absent").length, 0);
});
