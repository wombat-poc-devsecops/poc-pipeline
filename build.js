// "Build" inventado para la PoC: publica un source map, como un build de producción mal configurado.
const fs = require("fs");
fs.mkdirSync("dist", { recursive: true });
fs.writeFileSync("dist/app.js", 'console.log("hola");\n//# sourceMappingURL=app.js.map\n');
fs.writeFileSync("dist/app.js.map", JSON.stringify({ version: 3, sources: ["src/app.ts"], mappings: "" }));
