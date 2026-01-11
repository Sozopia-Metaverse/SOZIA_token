import { ethers, upgrades } from "hardhat";

async function main() {
  // [GET CONTRACT FACTORY]
  const MyToken = await ethers.getContractFactory("MyTokenUpgradeable");

  console.log("🚀 Deploying upgradeable contract to Sepolia...");

  // [DEPLOY PROXY CONTRACT]
  const proxy = await upgrades.deployProxy(MyToken, ["MyToken", "MTK"], {
    initializer: "initialize",
  });

  await proxy.waitForDeployment();
  console.log("✅ Proxy deployed at:", await proxy.getAddress());
}

// [EXECUTION]
main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
