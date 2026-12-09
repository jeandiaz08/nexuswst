// Capturas de pantalla del README (docs/screenshots/) contra el stack de desarrollo con el seed demo.
//
// Uso (desde scripts/screenshots/):
//   npm ci
//   NEXUS_DEMO_PASSWORD='<contraseña de los usuarios de prueba>' npm run capture -- --seed
//   npm run optimize
//
// Variables de entorno:
//   NEXUS_DEMO_PASSWORD  (obligatoria) contraseña de los usuarios de prueba de Keycloak. No se imprime.
//   NEXUS_BASE           URL de la aplicación (por defecto http://localhost)
//   NEXUS_USER_EMPAQUE / NEXUS_USER_JEFE / NEXUS_USER_ADMIN  usuarios demo de cada perfil
// --seed recarga el seed de desarrollo y el de demostración antes de capturar (igual que e2e/global-setup.ts).
// --only=desktop|mobile|tablet captura solo ese grupo.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";
import { deviceFrameHtml } from "./frame.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "..", "..");
const OUT = path.join(ROOT, "docs", "screenshots");
const RAW = path.join(os.tmpdir(), "nexuswst-screenshots-raw");
const BASE = process.env.NEXUS_BASE ?? "http://localhost";
const PASSWORD = process.env.NEXUS_DEMO_PASSWORD;
const USERS = {
  empaque: process.env.NEXUS_USER_EMPAQUE ?? "empaque@nexus.local",
  jefe: process.env.NEXUS_USER_JEFE ?? "jefe@nexus.local",
  admin: process.env.NEXUS_USER_ADMIN ?? "admin@nexus.local",
};
// Órdenes del seed demo, por su n° de orden (los ids cambian cada vez que se recarga el seed): una en
// empaque tomada por el usuario de empaque y una entregada con varios cambios de estado.
const PACKING_ORDER_REF = process.env.NEXUS_PACKING_ORDER_REF ?? "48257769221";
const HISTORY_ORDER_REF = process.env.NEXUS_HISTORY_ORDER_REF ?? "30003"; // de Pendiente a Entregada al courier
const DETAIL_ORDER_REF = process.env.NEXUS_DETAIL_ORDER_REF ?? "20006"; // visible en la primera página

const args = process.argv.slice(2);
const only = args.find((a) => a.startsWith("--only="))?.split("=")[1];
if (!PASSWORD) {
  console.error("Falta NEXUS_DEMO_PASSWORD (contraseña de los usuarios de prueba).");
  process.exit(1);
}

if (args.includes("--seed")) {
  execFileSync("docker", ["compose", "run", "--rm", "seed-dev"], { cwd: ROOT, stdio: "ignore" });
  execFileSync(
    "docker",
    ["compose", "exec", "-T", "postgres", "sh", "-c", 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 -q -f -'],
    { cwd: ROOT, input: readFileSync(path.join(ROOT, "frontend-web", "e2e", "seed", "seed_demo.sql")), stdio: ["pipe", "ignore", "inherit"] },
  );
  console.log("Seed de demostración recargado.");
}

// Oculta el indicador de Next en modo desarrollo y el cursor de texto; no toca la interfaz.
const CLEAN_CSS = "nextjs-portal{display:none!important}*{caret-color:transparent!important}";
const consoleErrors = [];

async function newContext(browser, { width, height, scale, mobile = false }) {
  const context = await browser.newContext({
    viewport: { width, height },
    deviceScaleFactor: scale,
    isMobile: mobile,
    hasTouch: mobile,
    locale: "es-CL",
    timezoneId: "America/Santiago",
    colorScheme: "light",
    reducedMotion: "reduce",
  });
  await context.addInitScript((css) => {
    const add = () => {
      const style = document.createElement("style");
      style.textContent = css;
      document.head.appendChild(style);
    };
    if (document.head) add();
    else document.addEventListener("DOMContentLoaded", add);
  }, CLEAN_CSS);
  context.on("page", (page) => watch(page));
  return context;
}

function watch(page) {
  page.on("console", (msg) => {
    if (msg.type() === "error") consoleErrors.push(`${page.url()} :: ${msg.text().slice(0, 200)}`);
  });
  page.on("pageerror", (err) => consoleErrors.push(`${page.url()} :: ${err.message.slice(0, 200)}`));
}

// Espera red inactiva, fuentes, imágenes y que terminen las animaciones finitas; sin esqueletos ni toasts.
async function settle(page) {
  await page.waitForLoadState("networkidle", { timeout: 20_000 }).catch(() => {});
  await page.evaluate(() => document.fonts.ready);
  // La condición debe cumplirse en 4 lecturas seguidas (~1,2 s): durante la carga de la sesión la
  // página aún no muestra esqueletos y una sola lectura daba un falso «listo».
  const ready = () =>
    page.evaluate(
      () =>
        !document.querySelector(".orders-skeleton, .detail-skeleton, [aria-label^='Cargando'], .toast, [aria-busy='true']") &&
        ![...document.querySelectorAll(".kpi strong")].some((kpi) => kpi.textContent === "—") &&
        [...document.images].every((img) => img.complete) &&
        (document.querySelector("main")?.innerText.trim().length ?? 1) > 0,
    );
  let stable = 0;
  const deadline = Date.now() + 30_000;
  while (stable < 4 && Date.now() < deadline) {
    stable = (await ready()) ? stable + 1 : 0;
    await page.waitForTimeout(300);
  }
  if (stable < 4) console.warn(`  (aviso) quedó un esqueleto, toast o imagen pendiente en ${page.url()}`);
  await page.evaluate(() =>
    Promise.all(
      document
        .getAnimations()
        .filter((a) => a.effect?.getComputedTiming().endTime !== Infinity)
        .map((a) => a.finished.catch(() => {})),
    ),
  );
  await page.mouse.move(0, 0);
  await page.waitForTimeout(400);
}

// Primer inicio de sesión sobre una base recién creada: a veces no entra al primer intento
// (condición de carrera conocida, ver README). Se reintenta una vez.
async function login(context, email, attempt = 1) {
  const page = await context.newPage();
  await page.goto(`${BASE}/login`);
  await page.waitForURL(/\/auth\/realms\//);
  await page.fill('input[name="username"]', email);
  await page.fill('input[name="password"]', PASSWORD);
  await page.locator('#kc-form-login button[type="submit"]').first().click();
  try {
    await page.locator(".sidebar").waitFor({ state: "visible", timeout: 45_000 });
    return page;
  } catch (err) {
    const debug = path.join(RAW, `login-fallido-${attempt}.png`);
    mkdirSync(RAW, { recursive: true });
    await page.screenshot({ path: debug }).catch(() => {});
    console.warn(`  (aviso) inicio de sesión sin éxito (intento ${attempt}), ruta=${new URL(page.url()).pathname}, captura: ${debug}`);
    await page.close();
    if (attempt >= 2) throw err;
    return login(context, email, attempt + 1);
  }
}

async function shot(page, file) {
  await settle(page);
  mkdirSync(path.dirname(file), { recursive: true });
  await page.screenshot({ path: file, fullPage: false, animations: "disabled", caret: "hide" });
  console.log(`  ✓ ${path.relative(ROOT, file)}`);
}

async function gotoAndShot(page, url, file) {
  await page.goto(`${BASE}${url}`);
  await shot(page, file);
}

async function loginScreen(page) {
  await page.goto(`${BASE}/login`);
  await page.waitForURL(/\/auth\/realms\//);
  await page.locator('input[name="username"]').waitFor();
}

// «Mi empaque» → tarjeta de la orden: abre /ordenes/empaque/<id>.
async function openPackingOrder(page) {
  await page.goto(`${BASE}/ordenes/empaque?tab=mine`);
  await settle(page);
  await page.getByRole("button", { name: new RegExp(`^Orden ${PACKING_ORDER_REF}`) }).click();
  await page.waitForURL(/\/ordenes\/empaque\/\d+/);
}

// Listado → búsqueda por n° de orden → fila → «Ver todo» del historial de estados.
async function openHistory(page) {
  await page.goto(`${BASE}/ordenes/todas/listado`);
  await settle(page);
  await page.getByPlaceholder("Buscar n° de orden").fill(HISTORY_ORDER_REF);
  const row = page.locator(".orders-list tbody tr", { hasText: HISTORY_ORDER_REF });
  await page.locator(".orders-list tbody tr").filter({ hasNotText: HISTORY_ORDER_REF }).first().waitFor({ state: "detached" }).catch(() => {});
  await row.first().click();
  await page.locator(".order-detail").waitFor();
  await settle(page);
  await page.getByRole("button", { name: "Ver todo" }).click();
  await page.locator('[aria-label="Historial de estados"]').waitFor();
}

// --- Escritorio -------------------------------------------------------------------------------
async function desktop(browser) {
  const viewport = { width: 1440, height: 1100, scale: 1 };
  const dir = path.join(OUT, "desktop");

  const anon = await newContext(browser, viewport);
  const page = await anon.newPage();
  await loginScreen(page);
  await shot(page, path.join(dir, "01-login.png"));
  await page.fill('input[name="username"]', USERS.empaque);
  await page.fill('input[name="password"]', "contraseña-incorrecta");
  await page.locator('#kc-form-login button[type="submit"]').first().click();
  await page.waitForLoadState("load");
  await shot(page, path.join(dir, "02-login-error.png"));
  await anon.close();

  const packer = await newContext(browser, viewport);
  const p = await login(packer, USERS.empaque);
  await gotoAndShot(p, "/ordenes/empaque", path.join(dir, "03-empaque.png"));
  await gotoAndShot(p, "/ordenes/empaque?tab=mine", path.join(dir, "04-mi-empaque.png"));
  await openPackingOrder(p);
  await shot(p, path.join(dir, "05-empaque-orden-abierta.png"));
  await packer.close();

  const boss = await newContext(browser, viewport);
  const j = await login(boss, USERS.jefe);
  await gotoAndShot(j, "/ordenes/todas/listado", path.join(dir, "06-ordenes.png"));
  await settle(j);
  await j.locator(".orders-kpis").getByText("En empaque", { exact: true }).click();
  await j.waitForURL(/status=packing/);
  await shot(j, path.join(dir, "07-ordenes-filtro-empaque.png"));
  // Detalle: se selecciona una fila visible de la primera página para que se vea resaltada.
  await j.goto(`${BASE}/ordenes/todas/listado`);
  await settle(j);
  await j.locator(".orders-list tbody tr", { hasText: DETAIL_ORDER_REF }).click();
  await j.locator(".order-detail").waitFor();
  await shot(j, path.join(dir, "08-orden-detalle.png"));
  await openHistory(j);
  await shot(j, path.join(dir, "09-historial-estados.png"));
  // Con el menú colapsado (función propia de la app) la tabla de retiro cabe completa.
  await j.goto(`${BASE}/ordenes/retiro?courier=blueexpress`);
  await j.getByRole("button", { name: "Colapsar menú" }).click();
  await shot(j, path.join(dir, "10-retiro-entrega-bluexpress.png"));
  await boss.close();

  const admin = await newContext(browser, viewport);
  const a = await login(admin, USERS.admin);
  await gotoAndShot(a, "/clientes/administracion?tab=solicitudes", path.join(dir, "11-solicitudes.png"));
  await admin.close();
}

// --- Responsive con marco de dispositivo --------------------------------------------------------
async function frame(browser, kind, rawFile, outFile, { width, height }) {
  const context = await browser.newContext({ deviceScaleFactor: 2, viewport: { width: width + 200, height: height + 200 } });
  const page = await context.newPage();
  const image = `data:image/png;base64,${readFileSync(rawFile).toString("base64")}`;
  await page.setContent(deviceFrameHtml(kind, image, width, height));
  await page.locator(".device img").evaluate((img) => img.decode());
  mkdirSync(path.dirname(outFile), { recursive: true });
  await page.locator(".device").screenshot({ path: outFile, omitBackground: true });
  console.log(`  ✓ ${path.relative(ROOT, outFile)} (con marco)`);
  await context.close();
}

async function mobile(browser) {
  const size = { width: 390, height: 844 };
  const opts = { ...size, scale: 2, mobile: true };
  const anon = await newContext(browser, opts);
  const page = await anon.newPage();
  await loginScreen(page);
  await shot(page, path.join(RAW, "mobile-01-login.png"));
  await anon.close();

  const boss = await newContext(browser, opts);
  const j = await login(boss, USERS.jefe);
  await gotoAndShot(j, "/ordenes/todas/listado", path.join(RAW, "mobile-02-ordenes.png"));
  await boss.close();

  await frame(browser, "phone", path.join(RAW, "mobile-01-login.png"), path.join(OUT, "mobile", "01-login.png"), size);
  await frame(browser, "phone", path.join(RAW, "mobile-02-ordenes.png"), path.join(OUT, "mobile", "02-ordenes.png"), size);
}

async function tablet(browser) {
  const size = { width: 820, height: 1180 };
  const opts = { ...size, scale: 2, mobile: true };
  const packer = await newContext(browser, opts);
  const p = await login(packer, USERS.empaque);
  await openPackingOrder(p);
  await shot(p, path.join(RAW, "tablet-01-empaque.png"));
  await packer.close();

  const boss = await newContext(browser, opts);
  const j = await login(boss, USERS.jefe);
  await openHistory(j);
  await shot(j, path.join(RAW, "tablet-02-historial.png"));
  await boss.close();

  await frame(browser, "tablet", path.join(RAW, "tablet-01-empaque.png"), path.join(OUT, "tablet", "01-empaque-orden-abierta.png"), size);
  await frame(browser, "tablet", path.join(RAW, "tablet-02-historial.png"), path.join(OUT, "tablet", "02-historial-estados.png"), size);
}

mkdirSync(RAW, { recursive: true });
const browser = await chromium.launch({ headless: true });
try {
  if (!only || only === "desktop") { console.log("Escritorio"); await desktop(browser); }
  if (!only || only === "mobile") { console.log("Celular"); await mobile(browser); }
  if (!only || only === "tablet") { console.log("Tablet"); await tablet(browser); }
} finally {
  await browser.close();
}
writeFileSync(path.join(RAW, "console-errors.txt"), consoleErrors.join("\n"));
console.log(consoleErrors.length ? `Errores de consola: ${consoleErrors.length} (ver ${path.join(RAW, "console-errors.txt")})` : "Sin errores de consola.");
