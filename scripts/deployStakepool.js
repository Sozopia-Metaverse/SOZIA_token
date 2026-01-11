require("dotenv").config();
const { ethers } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log("Deploying contracts with the account:", deployer.address);

  console.log("Account balance:", (await deployer.getBalance()).toString());

  const soziaAddress = process.env.SOZIA_ADDRESS
  const SOZIAStakepool = await ethers.getContractFactory("SOZIAStakepool");
  const contract = await SOZIAStakepool.deploy(soziaAddress, soziaAddress);

  await contract.deployed()

  console.log("SOZIAStakepool address:", contract.address);
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
      console.error(error);
      process.exit(1);
  });