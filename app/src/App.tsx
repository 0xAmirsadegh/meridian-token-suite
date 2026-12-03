import { useAccount } from "wagmi";
import { ADDRESSES, CHAIN_ID, REPO_URL } from "./contracts";
import { addressUrl, shortAddress } from "./format";
import { Header, WalletButton } from "./components/Header";
import { Stats } from "./components/Stats";
import { FaucetCard } from "./components/FaucetCard";
import { StakeCard } from "./components/StakeCard";
import { PositionCard } from "./components/PositionCard";
import { VotingCard } from "./components/VotingCard";
import { VestingSection } from "./components/VestingSection";

const CONTRACTS = [
  { name: "MeridianToken", address: ADDRESSES.token, role: "Fixed-supply governance token" },
  { name: "StakingRewards", address: ADDRESSES.staking, role: "Per-second staking rewards" },
  { name: "TokenVesting", address: ADDRESSES.vesting, role: "Cliff + linear vesting" },
  { name: "MeridianFaucet", address: ADDRESSES.faucet, role: "Test tokens with sponsored gas" },
];

export default function App() {
  const { isConnected, chainId } = useAccount();
  const ready = isConnected && chainId === CHAIN_ID;

  return (
    <div className="page">
      <Header />

      <main>
        <section className="hero">
          <p className="eyebrow">Live demo · Base Sepolia testnet</p>
          <h1>Token Launch Kit</h1>
          <p className="lead">
            A governance token, vesting and staking rewards, built with Solidity and Foundry and verified on-chain. Try the
            whole flow in under a minute. You only need a browser wallet, and we cover the gas.
          </p>
          <div className="hero-actions">
            <a className="btn btn-ghost" href={REPO_URL} target="_blank" rel="noreferrer">
              <GithubIcon /> Source code
            </a>
            <a className="btn btn-ghost" href="#contracts">
              Verified contracts
            </a>
          </div>
        </section>

        <Stats />

        <section className="section" aria-labelledby="try-title">
          <div className="section-head">
            <h2 id="try-title">Try it yourself</h2>
            <p className="muted">Connect → get test MRD (gas included) → stake → watch rewards stream in real time.</p>
          </div>

          {ready ? (
            <div className="cards">
              <FaucetCard />
              <StakeCard />
              <PositionCard />
              <VotingCard />
            </div>
          ) : (
            <div className="connect-panel">
              <ol className="how">
                <li>
                  <span className="step">1</span>
                  <div>
                    <strong>Connect a browser wallet</strong>
                    <p className="muted">MetaMask, Rabby or any EIP-6963 wallet. A brand-new, empty wallet is fine.</p>
                  </div>
                </li>
                <li>
                  <span className="step">2</span>
                  <div>
                    <strong>Get 1,000 test MRD</strong>
                    <p className="muted">Our relayer pays the gas and sends a little test ETH for your next steps.</p>
                  </div>
                </li>
                <li>
                  <span className="step">3</span>
                  <div>
                    <strong>Stake and earn</strong>
                    <p className="muted">See your rewards tick up every second, then claim or withdraw any time.</p>
                  </div>
                </li>
              </ol>
              <WalletButton />
            </div>
          )}
        </section>

        <VestingSection />

        <section className="section" id="contracts" aria-labelledby="contracts-title">
          <div className="section-head">
            <h2 id="contracts-title">Verified contracts</h2>
            <p className="muted">Source code verified on BaseScan (exact match). 58 unit and fuzz tests in CI.</p>
          </div>
          <ul className="contract-list">
            {CONTRACTS.map((c) => (
              <li key={c.address}>
                <div>
                  <p className="contract-name">{c.name}</p>
                  <p className="muted">{c.role}</p>
                </div>
                <a className="mono" href={`${addressUrl(c.address)}#code`} target="_blank" rel="noreferrer">
                  {shortAddress(c.address)} ↗
                </a>
              </li>
            ))}
          </ul>
        </section>
      </main>

      <footer className="footer">
        <p>Testnet demo: MRD and test ETH have no real-world value. Contracts are not audited.</p>
        <p>
          Built by{" "}
          <a href="https://github.com/0xAmirsadegh" target="_blank" rel="noreferrer">
            0xAmirsadegh
          </a>
        </p>
      </footer>
    </div>
  );
}

function GithubIcon() {
  return (
    <svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="currentColor">
      <path d="M12 .5C5.65.5.5 5.65.5 12a11.5 11.5 0 0 0 7.86 10.92c.58.1.79-.25.79-.56v-2c-3.2.7-3.88-1.37-3.88-1.37-.53-1.33-1.28-1.69-1.28-1.69-1.05-.72.08-.7.08-.7 1.16.08 1.77 1.19 1.77 1.19 1.03 1.77 2.7 1.26 3.36.96.1-.75.4-1.26.73-1.55-2.55-.29-5.24-1.28-5.24-5.68 0-1.26.45-2.28 1.19-3.09-.12-.29-.52-1.46.11-3.05 0 0 .97-.31 3.17 1.18a11 11 0 0 1 5.77 0c2.2-1.49 3.17-1.18 3.17-1.18.63 1.59.23 2.76.11 3.05.74.81 1.19 1.83 1.19 3.09 0 4.41-2.69 5.38-5.25 5.67.41.36.78 1.06.78 2.14v3.17c0 .31.21.67.8.56A11.5 11.5 0 0 0 23.5 12C23.5 5.65 18.35.5 12 .5Z" />
    </svg>
  );
}
