import { ethers, upgrades } from "hardhat";

async function main() {
  // [PROXY ADDRESS FROM PREVIOUS DEPLOYMENT]
  const PROXY_ADDRESS = "0xYourProxyAddressHere";

  // [GET NEW IMPLEMENTATION FACTORY]
  const MyTokenV2 = await ethers.getContractFactory("MyTokenV2Upgradeable");

  console.log("🔄 Upgrading proxy contract...");
  const upgraded = await upgrades.upgradeProxy(PROXY_ADDRESS, MyTokenV2);

  console.log("✅ Contract upgraded at:", await upgraded.getAddress());
}

// [EXECUTION]
main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});