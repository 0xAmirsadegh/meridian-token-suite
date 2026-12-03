import { parseAbi } from "viem";

export const CHAIN_ID = 84532; // Base Sepolia
export const EXPLORER = "https://sepolia.basescan.org";
export const REPO_URL = "https://github.com/0xAmirsadegh/meridian-token-suite";

export const ADDRESSES = {
  token: "0xc4C6bB3A0659810ed28554C0Db256304f089E8C7",
  vesting: "0xb7B37121b58Ef300F177332Df8BCad7e4B9637C3",
  staking: "0xCab9fe052d410ac9007641938E9e43a9Fbd1F60D",
  faucet: "0xE3290c8360127F1ac7e90660DE501167D249942d",
} as const;

export const tokenAbi = parseAbi([
  "function balanceOf(address account) view returns (uint256)",
  "function allowance(address owner, address spender) view returns (uint256)",
  "function approve(address spender, uint256 value) returns (bool)",
  "function totalSupply() view returns (uint256)",
  "function getVotes(address account) view returns (uint256)",
  "function delegates(address account) view returns (address)",
  "function delegate(address delegatee)",
]);

export const stakingAbi = parseAbi([
  "function totalStaked() view returns (uint256)",
  "function rewardRate() view returns (uint256)",
  "function periodFinish() view returns (uint256)",
  "function balanceOf(address account) view returns (uint256)",
  "function earned(address account) view returns (uint256)",
  "function stake(uint256 amount)",
  "function withdraw(uint256 amount)",
  "function getReward()",
  "function exit()",
]);

export const vestingAbi = parseAbi([
  "function scheduleCount() view returns (uint256)",
  "function getSchedule(uint256 id) view returns ((address beneficiary, uint64 start, uint64 cliff, uint64 end, bool revocable, bool revoked, uint128 total, uint128 released))",
  "function vestedAmount(uint256 id, uint64 timestamp) view returns (uint256)",
]);

export const faucetAbi = parseAbi([
  "function tokenAmount() view returns (uint256)",
  "function ethAmount() view returns (uint256)",
  "function cooldown() view returns (uint256)",
  "function nextClaimAt(address account) view returns (uint256)",
  "function canClaim(address account) view returns (bool)",
  "function claim()",
  "function claimFor(address recipient)",
]);

export const token = { address: ADDRESSES.token, abi: tokenAbi } as const;
export const staking = { address: ADDRESSES.staking, abi: stakingAbi } as const;
export const vesting = { address: ADDRESSES.vesting, abi: vestingAbi } as const;
export const faucet = { address: ADDRESSES.faucet, abi: faucetAbi } as const;
