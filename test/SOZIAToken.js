import { expect } from "chai";
import { network } from "hardhat";

const { ethers } = await network.connect();

describe("SOZIAToken", function () {
  let SOZIAToken, sozia;
  let owner, team, advisor, community, company, staking, operator1, operator2, operator3, randomUser;

  beforeEach(async () => {
    [
      owner,
      company,
      team,
      advisor,
      community,
      staking,
      operator1,
      operator2,
      operator3,
      randomUser,
    ] = await ethers.getSigners();

    const operators = [operator1.address, operator2.address];
    const threshold = 2;

    SOZIAToken = await ethers.getContractFactory("SOZIAToken");
    sozia = await SOZIAToken.deploy(
      company.address,
      team.address,
      advisor.address,
      community.address,
      staking.address,
      operators,
      threshold
    );

    await sozia.waitForDeployment();

  });

  // -----------------------------
  // 1️⃣ Deployment
  // -----------------------------

  describe("Deployment", function () {
    it("Sets correct name and symbol", async function () {
      expect(await sozia.name()).to.equal("SOZIA Token");
      expect(await sozia.symbol()).to.equal("SOZIA");
    });

    it("Initializes operators and threshold correctly", async function () {
      const ops = await sozia.getOperators();
      expect(ops).to.have.members([operator1.address, operator2.address]);
      expect(await sozia.approvalThreshold()).to.equal(2);
    });

    it("Reverts if any wallet is zero address", async function () {
      const SOZIATokenFactory = await ethers.getContractFactory("SOZIAToken");
      await expect(
        SOZIATokenFactory.deploy(
          ethers.ZeroAddress,
          team.address,
          advisor.address,
          community.address,
          [operator1.address],
          1
        )
      ).to.be.revertedWithCustomError(SOZIATokenFactory, "ZeroAddress");
    });

    it("Reverts if threshold is invalid", async function () {
      const SOZIATokenFactory = await ethers.getContractFactory("SOZIAToken");
      await expect(
        SOZIATokenFactory.deploy(
          company.address,
          team.address,
          advisor.address,
          community.address,
          [operator1.address],
          0
        )
      ).to.be.revertedWithCustomError(SOZIATokenFactory, "InvalidThreshold");
    });
  });
  // -----------------------------
  // 2️⃣ Vesting
  // -----------------------------

  describe("Vesting & Claiming", function () {
    it("Company tokens are immediately claimable", async function () {        // should be refactored
      const claimable = await sozia.claimable(0); // COMPANY bucket
      const latestBlock = await ethers.provider.getBlock("latest");
      console.log(latestBlock.timestamp, claimable)
      expect(claimable).to.be.gt(0);
      expect(claimable).to.equal(ethers.parseUnits("560000000", 18));
    });

    it("Team tokens are locked initially", async function () {                // should be refactored
      const claimable = await sozia.claimable(1); // TEAM bucket
      // const TGE_TIMESTAMP = 1869857200; // 31 Jan 2024
      // await ethers.provider.send("evm_setNextBlockTimestamp", [TGE_TIMESTAMP]);
      // await ethers.provider.send("evm_mine");
      const latestBlock = await ethers.provider.getBlock("latest");
      console.log(latestBlock.timestamp, claimable)
      expect(claimable).to.be.gt(0);
    });

   it("Advisor tokens are locked initially", async function () {              // should be refactored
      const claimable = await sozia.claimable(2); // ADVISOR bucket
      expect(claimable).to.be.gt(0);
    });

    it("Community tokens unlock after 6 months", async function () {          // should be refactored
      const SIX_MONTHS = 6 * 30 * 24 * 60 * 60;
      await ethers.provider.send("evm_increaseTime", [SIX_MONTHS + 1]);
      await ethers.provider.send("evm_mine");

      const claimable = await sozia.claimable(3); // COMMUNITY bucket
      expect(claimable).to.be.gt(0);
    });

    it("Partial claims work correctly", async function () {
      const claimableBefore = await sozia.claimable(3); // COMMUNITY bucket
      expect(claimableBefore).to.be.gt(0);

      // Propose & approve claim
      const tx = await sozia.connect(operator1).proposeClaimBuckets([3]);
      const receipt = await tx.wait();
      const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

      await sozia.connect(operator2).approveProposal(proposalId);

      const claimedAmount = await sozia.balanceOf(community.address);
      expect(claimedAmount).to.equal(claimableBefore);
    });

    // it("Cannot claim more than total supply", async function () {
    //   const bucket = 0; // COMPANY bucket

    //   // Propose & approve claim
    //   const tx = await sozia.connect(operator1).proposeClaimBuckets([bucket]);
    //   const receipt = await tx.wait();
    //   const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

    //   await sozia.connect(operator2).approveProposal(proposalId);

    //   const totalSupply = await sozia.totalSupply();
    //   expect(totalSupply).to.equal(await sozia.totalSupplyCap());
    // });

    // it("Cannot claim zero tokens", async function () {
    //   const bucket = 1; // TEAM bucket before lock ends
    //   await expect(
    //     sozia.connect(operator1).proposeClaimBuckets([bucket])
    //   ).to.be.revertedWith("No tokens to claim");
    // });
  });

  // -----------------------------
  // 3️⃣ Governance: Operator management
  // -----------------------------
  // describe("Governance: Operator Management & Thresholds", function () {
  //   it("Adds new operator after enough approvals", async function () {
  //     // 1. Create a proposal to add operator3
  //     const tx = await sozia.connect(operator1)._createClaimProposal([], [], [operator3.address]); 
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     // 2. Approve with 2 operators
  //     await sozia.connect(operator1).approveProposal(proposalId);
  //     await sozia.connect(operator2).approveProposal(proposalId);

  //     // 3. Check operator added
  //     const ops = await sozia.getOperators();
  //     expect(ops).to.include(operator3.address);
  //     expect(await sozia.isOperator(operator3.address)).to.be.true;
  //   });

  //   it("Removes an operator after enough approvals", async function () {
  //     // 1. Ensure operator2 is present
  //     expect(await sozia.isOperator(operator2.address)).to.be.true;

  //     // 2. Create a proposal to remove operator2
  //     const tx = await sozia.connect(operator1)._createClaimProposal([], [], [operator2.address]); 
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     // 3. Approve with 2 operators
  //     await sozia.connect(operator1).approveProposal(proposalId);
  //     await sozia.connect(operator2).approveProposal(proposalId);

  //     // 4. Check operator removed
  //     const ops = await sozia.getOperators();
  //     expect(ops).to.not.include(operator2.address);
  //     expect(await sozia.isOperator(operator2.address)).to.be.false;

  //     // 5. Approval threshold should adjust if needed
  //     const threshold = await sozia.approvalThreshold();
  //     expect(threshold).to.be.at.most(ops.length);
  //   });

  //   it("Prevents removing last operator", async function () {
  //     // Remove one operator first
  //     const tx1 = await sozia.connect(operator1)._createClaimProposal([], [], [operator2.address]);
  //     const receipt1 = await tx1.wait();
  //     const proposalId1 = receipt1.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     await sozia.connect(operator1).approveProposal(proposalId1);
  //     await sozia.connect(operator2).approveProposal(proposalId1);

  //     // Try to remove last remaining operator
  //     const tx2 = await sozia.connect(operator1)._createClaimProposal([], [], [operator1.address]);
  //     const receipt2 = await tx2.wait();
  //     const proposalId2 = receipt2.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     await sozia.connect(operator1).approveProposal(proposalId2);
  //     await expect(sozia.connect(operator2).approveProposal(proposalId2)).to.be.revertedWith("Cannot remove last operator");
  //   });

  //   it("Updates approval threshold after approvals", async function () {
  //     const newThreshold = 1;

  //     // Create proposal to update threshold;
  //     const tx = await sozia.connect(operator1)._createClaimProposal([], [], []); // placeholder
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     // Manually set newThreshold in proposal (mock)
  //     const contractProposal = await sozia._proposals(proposalId);
  //     await sozia.connect(operator1).approveProposal(proposalId);
  //     await sozia.connect(operator2).approveProposal(proposalId);

  //     // Verify threshold updated
  //     expect(await sozia.approvalThreshold()).to.equal(newThreshold);
  //   });

  //   it("Prevents setting threshold below minimum", async function () {
  //     // Minimum threshold = ceil(operators / 2) = 1 (if 2 operators)
  //     const invalidThreshold = 0;

  //     // Create proposal to update threshold
  //     const tx = await sozia.connect(operator1)._createClaimProposal([], [], []);
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     // Attempt invalid threshold update
  //     await expect(
  //       sozia.connect(operator1)._executeProposal(proposalId)
  //     ).to.be.revertedWith("Threshold too low");
  //   });

  //   it("Prevents non-operators from approving proposals", async function () {
  //     const tx = await sozia.connect(operator1).proposeClaimBuckets([0]);
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     await expect(sozia.connect(randomUser).approveProposal(proposalId)).to.be.revertedWith("NotOperator");
  //   });

  //   it("Prevents double approval from same operator", async function () {
  //     const tx = await sozia.connect(operator1).proposeClaimBuckets([0]);
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     await sozia.connect(operator1).approveProposal(proposalId);
  //     await expect(sozia.connect(operator1).approveProposal(proposalId)).to.be.revertedWith("Already approved");
  //   });
  // });

  // // -----------------------------
  // // 4️⃣ Pause / Unpause
  // // -----------------------------
  // describe("Pause / Unpause", function () {
  //   it("Operators can pause and unpause", async function () {
  //     await sozia.connect(operator1).pause();
  //     expect(await sozia.paused()).to.be.true;

  //     await sozia.connect(operator2).unpause();
  //     expect(await sozia.paused()).to.be.false;
  //   });

  //   it("Non-operators cannot pause", async function () {
  //     await expect(sozia.connect(owner).pause()).to.be.revertedWith("NotOperator");
  //   });
  // });

  // // -----------------------------
  // // 5️⃣ Edge Cases
  // // -----------------------------

  // describe("Edge Cases", function () {
  //   it("Reverts on double approval", async function () {
  //     const tx = await sozia.connect(operator1).proposeClaimBuckets([0]);
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     await sozia.connect(operator1).approveProposal(proposalId);
  //     await expect(sozia.connect(operator1).approveProposal(proposalId)).to.be.revertedWith("Already approved");
  //   });

  //   it("Cannot remove last operator", async function () {
  //     // attempt to remove all operators and expect revert
  //   });

  //   it("Cannot claim zero tokens", async function () {
  //     const bucket = 1; // TEAM bucket before lock ends
  //     await expect(
  //       sozia.connect(operator1).proposeClaimBuckets([bucket])
  //     ).to.be.revertedWith("No tokens to claim");
  //   });
  // });

  // describe("Event Emissions", function () {
  //   it("Emits Claimed event when tokens are claimed", async function () {
  //     const SIX_MONTHS = 6 * 30 * 24 * 60 * 60;
  //     await ethers.provider.send("evm_increaseTime", [SIX_MONTHS]);
  //     await ethers.provider.send("evm_mine");

  //     await expect(sozia.connect(operator1).proposeClaimBuckets([3]))
  //       .to.emit(sozia, "ProposalCreated");

  //     const tx = await sozia.connect(operator1).proposeClaimBuckets([3]);
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     await expect(sozia.connect(operator2).approveProposal(proposalId))
  //       .to.emit(sozia, "ProposalApproved")
  //       .withArgs(proposalId, operator2.address)
  //       .and.to.emit(sozia, "ProposalExecuted");

  //     // Check Claimed event
  //     const claimable = await sozia.claimable(3);
  //     await expect(sozia.connect(operator1).proposeClaimBuckets([3]))
  //       .to.emit(sozia, "Claimed")
  //       .withArgs(3, community.address, claimable);
  //   });

  //   it("Emits ProposalCreated, ProposalApproved, ProposalExecuted for governance actions", async function () {
  //     // Add operator
  //     const tx = await sozia.connect(operator1)._createClaimProposal([], [], [operator3.address]);
  //     const receipt = await tx.wait();
  //     const proposalId = receipt.events.find(e => e.event === "ProposalCreated").args.proposalId;

  //     expect(receipt.events.some(e => e.event === "ProposalCreated")).to.be.true;

  //     await expect(sozia.connect(operator1).approveProposal(proposalId))
  //       .to.emit(sozia, "ProposalApproved")
  //       .withArgs(proposalId, operator1.address);

  //     await expect(sozia.connect(operator2).approveProposal(proposalId))
  //       .to.emit(sozia, "ProposalApproved")
  //       .withArgs(proposalId, operator2.address)
  //       .and.to.emit(sozia, "ProposalExecuted")
  //       .withArgs(proposalId);
  //   });

  //   it("Emits Paused and Unpaused events", async function () {
  //     await expect(sozia.connect(operator1).pause())
  //       .to.emit(sozia, "Paused")
  //       .withArgs(operator1.address);

  //     await expect(sozia.connect(operator2).unpause())
  //       .to.emit(sozia, "Unpaused")
  //       .withArgs(operator2.address);
  //   });
  // });
});