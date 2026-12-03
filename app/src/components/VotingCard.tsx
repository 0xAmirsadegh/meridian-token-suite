import { zeroAddress } from "viem";
import { useAccount, useReadContracts, useWriteContract } from "wagmi";
import { token } from "../contracts";
import { fmt, shortAddress } from "../format";
import { useTx } from "../useTx";
import { TxStatus } from "./TxStatus";

export function VotingCard() {
  const { address } = useAccount();
  const { writeContractAsync } = useWriteContract();
  const tx = useTx();

  const { data } = useReadContracts({
    contracts: [
      { ...token, functionName: "balanceOf", args: address ? [address] : undefined },
      { ...token, functionName: "getVotes", args: address ? [address] : undefined },
      { ...token, functionName: "delegates", args: address ? [address] : undefined },
    ],
    query: { enabled: !!address, refetchInterval: 15_000 },
  });
  const balance = data?.[0]?.result as bigint | undefined;
  const votes = data?.[1]?.result as bigint | undefined;
  const delegatee = data?.[2]?.result as `0x${string}` | undefined;

  const active = !!delegatee && delegatee !== zeroAddress;
  const toSelf = active && !!address && delegatee.toLowerCase() === address.toLowerCase();

  function activate() {
    if (!address) return;
    tx.run(() => writeContractAsync({ ...token, functionName: "delegate", args: [address] }));
  }

  return (
    <article className="card">
      <header className="card-head">
        <span className="step step-alt">✦</span>
        <div>
          <h2>Voting power</h2>
          <p className="muted">
            MRD is DAO-ready (ERC-5805). Tokens count as votes once delegated, and every change is checkpointed on-chain.
          </p>
        </div>
      </header>

      <dl className="kv">
        <div>
          <dt>Wallet MRD</dt>
          <dd>{fmt(balance)}</dd>
        </div>
        <div>
          <dt>Voting power</dt>
          <dd>{fmt(votes)}</dd>
        </div>
      </dl>

      {active ? (
        <p className="tx tx-ok">
          {toSelf ? "Active: your wallet votes with its own MRD." : `Delegated to ${shortAddress(delegatee!)}.`}
        </p>
      ) : (
        <button className="btn btn-ghost btn-block" onClick={activate} disabled={tx.busy || !address}>
          {tx.busy ? "Activating…" : "Activate voting power (delegate to self)"}
        </button>
      )}
      <TxStatus tx={tx} doneText="Voting power activated." />
    </article>
  );
}
