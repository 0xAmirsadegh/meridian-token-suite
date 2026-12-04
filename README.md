# Meridian Token Suite

**A production-style token launch kit: fixed-supply governance token, team/investor vesting, and staking rewards, built with Solidity 0.8, OpenZeppelin 5 and Foundry.**

![CI](https://github.com/0xAmirsadegh/meridian-token-suite/actions/workflows/test.yml/badge.svg)
![Solidity](https://img.shields.io/badge/Solidity-0.8.28-363636)
![License](https://img.shields.io/badge/license-MIT-green)

**Live demo: [meridian-token-suite.netlify.app](https://meridian-token-suite.netlify.app)**. Connect any browser wallet, get test tokens with gas included, stake and watch rewards stream in real time.

> Demo project. Deployed on Base Sepolia testnet for demonstration only. Not audited; do not use with real funds without an independent security review.

---

## What it does

Launching a token needs more than an ERC-20. Teams also need to lock allocations for founders and investors, and give holders a reason to hold. This suite covers the three contracts almost every launch needs, plus a faucet that powers the live demo:

| Contract | Purpose | Key features |
|---|---|---|
| [`MeridianToken`](src/MeridianToken.sol) | The token (MRD) | Fixed 1B supply, no mint function, no owner · EIP-2612 gasless approvals · burnable · ERC-5805 voting power (DAO-ready) |
| [`TokenVesting`](src/TokenVesting.sol) | Lock team, advisor and investor allocations | Unlimited schedules per beneficiary · cliff + linear unlock · optional revocation that never touches already-vested tokens · fully funded at creation |
| [`StakingRewards`](src/StakingRewards.sol) | Reward long-term holders | Pro-rata, per-second reward streaming · top-ups mid-period · pause new stakes without ever locking withdrawals |
| [`MeridianFaucet`](src/MeridianFaucet.sol) | Let anyone try the live demo | 1,000 test MRD per address per day · relayer-sponsored gas so a brand-new wallet starts from zero · on-chain cooldown · pausable |

## Architecture

```mermaid
flowchart LR
    T[Treasury multisig] -->|holds 1B MRD| MRD[(MeridianToken)]
    T -->|createSchedule| V[TokenVesting]
    T -->|notifyRewardAmount| S[StakingRewards]
    V -->|release after cliff| B[Team / investors]
    U[Holders] -->|stake / withdraw| S
    S -->|getReward| U
    MRD -. delegate votes .-> G[Future DAO Governor]
    T -->|fund MRD + ETH| F[MeridianFaucet]
    R[Relayer backend] -->|claimFor| F
    F -->|test MRD + gas| U
```

## Live demo dApp

The [`app/`](app) folder holds the front-end, deployed on Netlify.

- **Stack:** React, TypeScript, Vite, wagmi and viem. Browser wallets are discovered automatically through EIP-6963.
- **Gasless onboarding:** a Netlify Function ([`app/netlify/functions/claim.ts`](app/netlify/functions/claim.ts)) acts as the relayer. It calls `MeridianFaucet.claimFor`, so a brand-new wallet with zero ETH receives test MRD plus enough gas for its next transactions. The relayer key lives only in Netlify's environment variables.
- **Live numbers:** stats, positions and vesting timelines are read directly from the contracts. Earned rewards are extrapolated client-side between refreshes with the contract's own formula, so they visibly tick every 100 ms.
- **Resilient RPC:** reads, gas estimation and the relayer use a fallback list of public Base Sepolia RPCs, so one throttled provider (or a slow RPC configured inside a visitor's wallet) doesn't break the demo.
- **Safe defaults:** exact-amount approvals (no unlimited allowances), clear transaction states, and one automatic retry if the relayer request hits a network error.

```bash
cd app && npm install && npm run dev
```

## Design decisions

- **No mint, no owner on the token.** The full supply is minted once to a treasury. Holders never have to trust that supply won't be inflated later.
- **Funded-at-creation vesting.** `createSchedule` pulls tokens in the same transaction, so the contract can never promise more than it holds. `totalLocked` always equals the contract balance (fuzz-tested).
- **Fair revocation.** Revoking returns only the *unvested* part. Everything vested up to that second stays claimable by the beneficiary, forever.
- **Exit is always open.** Pausing staking blocks new deposits only. `withdraw`, `getReward` and `exit` never pause.
- **Same-token staking is safe.** Rewards are pulled in at `notifyRewardAmount`, and the reward rate rounds down, so the pool stays solvent even when the staking and reward token are the same (fuzz-tested).
- **Timestamp voting clock (ERC-6372).** Voting checkpoints behave the same on Ethereum and on Layer 2 networks with irregular block times.
- **Gasless onboarding for the demo.** The dApp's backend relayer calls `claimFor`, paying the gas and sending a small ETH drip with the test tokens, so visitors need only a wallet. The drip is skipped for wallets that already have gas, and the cooldown is enforced on-chain, not by the server.
- **2-step ownership.** Admin rights move only after the new owner accepts, which prevents losing control through a typo.
- **Custom errors and events everywhere,** for cheaper reverts and easy indexing by front-ends and subgraphs.

## Testing

```bash
forge test            # unit + fuzz tests
forge test --gas-report
forge coverage
```

The test suite covers:

- **Token:** supply, burning, EIP-2612 permit signatures, delegation, historical vote lookups
- **Vesting:** cliff boundaries, linear unlock math, multiple releases, revocation at any point, access control
- **Staking:** sole and pro-rata distribution, late joiners, mid-period top-ups, pause behaviour, admin guards
- **Faucet:** self and relayed claims, gas-drip rules, shared cooldown, empty-faucet handling, reentrancy attempt, admin guards
- **Fuzz properties:** vested amount is monotonic and capped · vesting contract balance always equals `totalLocked` · staking pool never owes more than it was funded · faucet allows one claim per address per cooldown

## Quick start

Requires [Foundry](https://book.getfoundry.sh/getting-started/installation).

```bash
git clone https://github.com/0xAmirsadegh/meridian-token-suite.git
cd meridian-token-suite
forge install OpenZeppelin/openzeppelin-contracts@v5.1.0 foundry-rs/forge-std
forge build
forge test
```

## Deploy to a testnet

```bash
cp .env.example .env              # add RPC URLs and an Etherscan API key
source .env
cast wallet import deployer --interactive   # encrypted keystore, no raw private keys in files

forge script script/Deploy.s.sol \
  --rpc-url base_sepolia \
  --account deployer --sender <YOUR_ADDRESS> \
  --broadcast --verify
```

By default the script also seeds demo data (two vesting schedules and a 30-day reward period) so the dashboard has data right away. Set `SEED_DEMO=false` to skip it.

The demo faucet is deployed separately with `script/DeployFaucet.s.sol` (set `MRD_TOKEN` and `RELAYER_ADDRESS`).

## Deployments (Base Sepolia)

| Contract | Address |
|---|---|
| MeridianToken | [`0xc4C6bB3A0659810ed28554C0Db256304f089E8C7`](https://sepolia.basescan.org/address/0xc4C6bB3A0659810ed28554C0Db256304f089E8C7#code) |
| TokenVesting | [`0xb7B37121b58Ef300F177332Df8BCad7e4B9637C3`](https://sepolia.basescan.org/address/0xb7B37121b58Ef300F177332Df8BCad7e4B9637C3#code) |
| StakingRewards | [`0xCab9fe052d410ac9007641938E9e43a9Fbd1F60D`](https://sepolia.basescan.org/address/0xCab9fe052d410ac9007641938E9e43a9Fbd1F60D#code) |
| MeridianFaucet | [`0xE3290c8360127F1ac7e90660DE501167D249942d`](https://sepolia.basescan.org/address/0xE3290c8360127F1ac7e90660DE501167D249942d#code) |

## Security notes

- Built on audited OpenZeppelin 5 primitives (`ERC20Votes`, `SafeERC20`, `ReentrancyGuard`, `Ownable2Step`, `Pausable`).
- Checks-effects-interactions ordering plus reentrancy guards on every state-changing external function.
- Known property of the staking model: rewards streamed while nobody is staked are not distributed. Start a reward period after the first stakes arrive.
- Vesting and staking assume standard ERC-20 behaviour (no fee-on-transfer or rebasing tokens).
- Recommended for production: treasury and owner roles held by a multisig, plus an independent audit.

## License

MIT
