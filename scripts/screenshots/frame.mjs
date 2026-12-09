// Marco de dispositivo genérico (HTML/CSS, sin logos ni marcas) para las capturas responsive.
// El HTML se renderiza con Playwright y se captura solo `.device`, con fondo transparente.
// kind: "phone" (cámara y altavoz en el bisel superior) o "tablet" (cámara frontal centrada).
export function deviceFrameHtml(kind, imageSrc, width, height) {
  const phone = kind === "phone";
  const side = phone ? 14 : 26; // bisel lateral
  const top = phone ? 40 : 30; // bisel superior (cámara)
  const bottom = phone ? 30 : 30;
  const radius = phone ? 58 : 44;
  const screenRadius = phone ? 30 : 16;
  return `<!DOCTYPE html>
<html><head><meta charset="utf-8"><style>
  html, body { margin: 0; background: transparent; }
  body { padding: 40px; }
  .device { position: relative; display: inline-block; padding: 0 5px; }
  .body {
    position: relative;
    width: ${width}px; height: ${height}px;
    padding: ${top}px ${side}px ${bottom}px;
    border-radius: ${radius}px;
    background: linear-gradient(160deg, #2b2d33 0%, #16171b 55%, #0f1013 100%);
    box-shadow: inset 0 0 0 2px #3c3f47, inset 0 0 0 5px #0b0c0e, inset 0 0 0 6px #24262b;
  }
  .screen {
    width: ${width}px; height: ${height}px; overflow: hidden;
    border-radius: ${screenRadius}px; background: #fff;
    box-shadow: 0 0 0 1.5px #050506;
  }
  .screen img { display: block; width: ${width}px; height: ${height}px; }
  .camera {
    position: absolute; top: ${Math.round(top / 2) - 5}px; left: 50%;
    width: 10px; height: 10px; margin-left: ${phone ? 38 : -5}px; border-radius: 50%;
    background: radial-gradient(circle at 35% 35%, #4a5a78 0%, #1a2233 45%, #05070b 100%);
    box-shadow: 0 0 0 2px #090a0c;
  }
  .speaker {
    position: absolute; top: ${Math.round(top / 2) - 3}px; left: 50%;
    width: 64px; height: 6px; margin-left: -32px; border-radius: 3px;
    background: #08090b; box-shadow: inset 0 1px 1px #000, 0 0 0 1px #24262b;
  }
  .btn { position: absolute; width: 5px; background: linear-gradient(90deg, #121316, #2e3036); }
  .btn.left { left: 0; border-radius: 3px 0 0 3px; }
  .btn.right { right: 0; border-radius: 0 3px 3px 0; background: linear-gradient(90deg, #2e3036, #121316); }
</style></head><body>
  <div class="device">
    ${phone
      ? `<span class="btn left" style="top:170px;height:56px"></span>
         <span class="btn left" style="top:240px;height:56px"></span>
         <span class="btn right" style="top:210px;height:90px"></span>`
      : `<span class="btn right" style="top:120px;height:70px"></span>`}
    <div class="body">
      ${phone ? '<span class="speaker"></span>' : ""}
      <span class="camera"></span>
      <div class="screen"><img src="${imageSrc}" alt=""></div>
    </div>
  </div>
</body></html>`;
}
