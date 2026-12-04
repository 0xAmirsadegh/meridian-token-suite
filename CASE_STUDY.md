# Case Study: Meridian Token Suite

*Portfolio demo project: token launch infrastructure on an EVM Layer 2*

## The problem

Most token launches need the same three pieces: a token holders can trust, vesting that keeps founders and investors aligned, and staking that rewards long-term holders. Teams often glue these together from tutorials, and that's where launches go wrong: inflatable supplies, vesting contracts that can't actually pay out, or staking pools that lock users in.

## The solution

A complete, tested launch kit of three contracts designed together:

- **Governance-ready token.** A fixed 1B supply with no mint function and no admin. It supports gasless approvals (EIP-2612) and on-chain voting power, so a DAO can be added later without migrating the token.
- **Vesting.** Unlimited cliff-plus-linear schedules for team, advisors and investors. Each schedule is funded when it's created, and revocation is fair: vested tokens always stay with the beneficiary.
- **Staking rewards.** Per-second, pro-rata rewards based on the proven Synthetix model. The pool stays solvent even when the staking and reward token are the same, and withdrawals can never be paused.
- **Try-it-yourself demo.** A testnet faucet plus a gas-paying relayer let any visitor get test tokens and use the dApp with a brand-new, empty wallet.

## Results

- 4 contracts, ~600 lines of Solidity, fully commented with NatSpec
- 58 unit and fuzz tests covering the key safety properties (solvency, vesting caps, balance accounting)
- CI pipeline on every commit: formatting, build, tests, gas report
- One-command deployment with contract verification on the block explorer
- Deployed and verified on Base Sepolia testnet: [MeridianToken](https://sepolia.basescan.org/address/0xc4C6bB3A0659810ed28554C0Db256304f089E8C7#code) · [TokenVesting](https://sepolia.basescan.org/address/0xb7B37121b58Ef300F177332Df8BCad7e4B9637C3#code) · [StakingRewards](https://sepolia.basescan.org/address/0xCab9fe052d410ac9007641938E9e43a9Fbd1F60D#code) · [MeridianFaucet](https://sepolia.basescan.org/address/0xE3290c8360127F1ac7e90660DE501167D249942d#code)
- Live demo dApp at https://meridian-token-suite.netlify.app: get test tokens with gas included, stake, and watch rewards tick up every second

## Tech stack

Solidity 0.8.28 · OpenZeppelin Contracts 5 · Foundry (forge, cast) · React · TypeScript · wagmi · viem · Netlify Functions · GitHub Actions · Base Sepolia (EVM Layer 2)

## What a client gets from this kind of work

- Contracts built on audited building blocks, with clear documentation for auditors
- Security-first defaults: no hidden admin powers, 2-step ownership, users can always exit
- A test suite and deployment scripts the client's own team can maintain

**Links:** Live demo: https://meridian-token-suite.netlify.app · Source code: https://github.com/0xAmirsadegh/meridian-token-suite
