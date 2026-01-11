import fs from "fs";
import path from "path";

async function main() {
  const artifactsPath = path.join("./artifacts/contracts");

  function getJsonFiles(dir) {
    let results = [];
    const list = fs.readdirSync(dir);
    list.forEach((file) => {
      const filePath = path.join(dir, file);
      const stat = fs.statSync(filePath);
      if (stat && stat.isDirectory()) {
        results = results.concat(getJsonFiles(filePath));
      } else if (file.endsWith(".json")) {
        results.push(filePath);
      }
    });
    return results;
  }

  const jsonFiles = getJsonFiles(artifactsPath);

  console.log("Contract sizes (runtime bytecode):");
  for (const file of jsonFiles) {
    const artifact = JSON.parse(fs.readFileSync(file, "utf8"));
    const bytecode = artifact.deployedBytecode;
    if (bytecode && bytecode.length > 2) {
      console.log(
        path.relative(artifactsPath, file).replace(".json", ""),
        "→",
        bytecode.length / 2,
        "bytes"
      );
    }
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});