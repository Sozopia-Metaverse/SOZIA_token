import type { HardhatUserConfig } from "hardhat/config";

import hardhatToolboxMochaEthersPlugin from "@nomicfoundation/hardhat-toolbox-mocha-ethers";
import { configVariable } from "hardhat/config";

const config: HardhatUserConfig = {
  plugins: [hardhatToolboxMochaEthersPlugin],
  solidity: {
    profiles: {
      default: {
        version: "0.8.28",
      },
      production: {
        version: "0.8.28",
        settings: {
          optimizer: {
            enabled: true,
            runs: 200,
          },
        },
      },
    },
  },
  networks: {
    hardhatMainnet: {
      type: "edr-simulated",
      chainType: "l1",
    },
    hardhatOp: {
      type: "edr-simulated",
      chainType: "op",
    },
    sepolia: {
      type: "http",
      chainType: "l1",
      url: configVariable("SEPOLIA_RPC_URL"),
      // accounts: [configVariable("SEPOLIA_PRIVATE_KEY")],
      accounts: {
        mnemonic: configVariable("SEPOLIA_MNEMONIC"),
        path: "m/44'/60'/0'/0", // standard Ethereum derivation path
      },
    },
  },
};

export default config;


import dotenv from "dotenv";
dotenv.config();

const SEPOLIA_RPC = process.env.SEPOLIA_RPC!;
const MNEMONIC = process.env.MNEMONIC!;
const ETHERSCAN_API_KEY = process.env.ETHERSCAN_API_KEY!;
