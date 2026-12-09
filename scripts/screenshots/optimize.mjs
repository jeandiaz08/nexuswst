// Comprime los PNG de docs/screenshots/ (meta: menos de 400 KB por imagen). Primero sin pérdida
// (zlib nivel 9 con filtrado adaptativo, vía sharp). Solo si eso no basta para bajar de 400 KB se usa
// paleta cuantizada con libimagequant (el motor de pngquant) a calidad máxima: con calidad menor el
// dithering dejaba manchas visibles en las zonas oscurecidas por los modales.
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import sharp from "sharp";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..");
const DIR = path.join(ROOT, "docs", "screenshots");
const LIMIT = 400 * 1024;
const kb = (bytes) => `${(bytes / 1024).toFixed(0)} KB`;

const files = readdirSync(DIR, { recursive: true })
  .filter((f) => f.endsWith(".png"))
  .map((f) => path.join(DIR, f))
  .sort();

let over = 0;
for (const file of files) {
  const input = readFileSync(file);
  const before = input.length;
  const lossless = await sharp(input).png({ compressionLevel: 9, effort: 10, adaptiveFiltering: true }).toBuffer();
  let best = lossless.length < input.length ? lossless : input;
  if (best.length > LIMIT) {
    const palette = await sharp(input).png({ palette: true, quality: 100, effort: 10, compressionLevel: 9, dither: 0 }).toBuffer();
    if (palette.length < best.length) best = palette;
  }
  if (best !== input) writeFileSync(file, best);
  const { width, height } = await sharp(best).metadata();
  const after = best.length;
  if (after > LIMIT) over++;
  console.log(`${path.relative(DIR, file).replaceAll("\\", "/").padEnd(40)} ${`${width}x${height}`.padEnd(10)} ${kb(before).padStart(7)} → ${kb(after).padStart(7)}${after > LIMIT ? "  ⚠ sobre 400 KB" : ""}`);
}
console.log(over ? `${over} imagen(es) sobre 400 KB.` : "Todas bajo 400 KB.");
