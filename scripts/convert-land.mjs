// Converts Natural Earth 1:110m land GeoJSON into data/land.json for MLab Founder.
// Usage: node scripts/convert-land.mjs [path-to-ne_110m_land.geojson]
// Without an argument the file is downloaded from naturalearthdata / GitHub.
// Source data is public domain: https://www.naturalearthdata.com/
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const SOURCE =
  'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_110m_land.geojson';
const OUT = fileURLToPath(new URL('../data/land.json', import.meta.url));

const raw = process.argv[2]
  ? readFileSync(process.argv[2], 'utf8')
  : await (await fetch(SOURCE)).text();
const src = JSON.parse(raw);

function ringArea(ring) {
  let a = 0;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    a += ring[j][0] * ring[i][1] - ring[i][0] * ring[j][1];
  }
  return Math.abs(a / 2);
}

const rings = [];
for (const feature of src.features) {
  const g = feature.geometry;
  const polygons = g.type === 'Polygon' ? [g.coordinates] : g.coordinates;
  for (const polygon of polygons) {
    for (const ring of polygon) {
      const out = [];
      for (const [lon, lat] of ring) {
        const p = [Math.round(lon * 10) / 10, Math.round(lat * 10) / 10];
        const prev = out[out.length - 1];
        if (!prev || prev[0] !== p[0] || prev[1] !== p[1]) out.push(p);
      }
      if (out.length < 4) continue;
      if (ringArea(out) < 0.5) continue; // drop tiny islands
      rings.push(out);
    }
  }
}
rings.sort((a, b) => ringArea(b) - ringArea(a));

mkdirSync(dirname(OUT), { recursive: true });
writeFileSync(OUT, JSON.stringify(rings));
console.log(
  `land.json: ${rings.length} rings, ${rings.reduce((n, r) => n + r.length, 0)} points`,
);
