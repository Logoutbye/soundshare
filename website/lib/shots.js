import fs from "node:fs";
import path from "node:path";
// Finds public/screenshots/<name>.png|jpg|webp when the site is built.
export const shot = (name) => {
  const ext = ["png", "jpg", "webp"].find((e) => fs.existsSync(path.join(process.cwd(), "public/screenshots", `${name}.${e}`)));
  return ext ? `/screenshots/${name}.${ext}` : null;
};
