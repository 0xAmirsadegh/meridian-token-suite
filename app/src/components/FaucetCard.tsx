import { useState } from "react";
import { useAccount, useBalance, useReadContracts, useWriteContract } from "wagmi";
import { faucet, token } from "../contracts";
import { duration, fmt } from "../format";
import { useNow } from "../useNow";
import { useTx } from "../useTx";
import { TxStatus } from "./TxStatus";

type Hash = `0x${string}`;

export function FaucetCard() {
  const { address } = useAccount();
  const now = Math.floor(useNow(1000) / 1000);
  const tx = useTx();
  const { writeContractAsync } = useWriteContract();
  const [relayFailed, setRelayFailed] = useState(false);

  const { data } = useReadContracts({
    contracts: [
      { ...faucet, functionName: "nextClaimAt", args: address ? [address] : undefined },
      { ...faucet, functionName: "tokenAmount" },
      { ...token, functionName: "balanceOf", args: address ? [address] : undefined },
    ],
    query: { enabled: !!address, refetchInterval: 10_000 },
  });
  const { data: ethBalance } = useBalance({ address, query: { enabled: !!address, refetchInterval: 10_000 } });

  const nextClaimAt = Number((data?.[0]?.result as bigint | undefined) ?? 0n);
  const tokenAmount = data?.[1]?.result as bigint | undefined;
  const mrdBalance = data?.[2]?.result as bigint | undefined;
  const waiting = nextClaimAt > now;
  const hasGas = (ethBalance?.value ?? 0n) > 0n;

  async function claimGasless() {
    setRelayFailed(false);
    const hash = await tx.run(async () => {
      const res = await fetch("/api/claim", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ address }),
      });
      const body = (await res.json().catch(() => ({}))) as { hash?: Hash; error?: string };
      if (!res.ok || !body.hash) throw new Error(body.error ?? `Faucet service unavailable (${res.status}).`);
      return body.hash;
    });
    if (!hash) setRelayFailed(true);
  }

  function claimSelf() {
    tx.run(() => writeContractAsync({ ...faucet, functionName: "claim" }));
  }

  return (
    <article className="card">
      <header className="card-head">
        <span className="step">1</span>
        <div>
          <h2>Get test tokens</h2>
          <p className="muted">
            {fmt(tokenAmount, 0) === "—" ? "1,000" : fmt(tokenAmount, 0)} MRD per wallet per day. We pay the gas and send
            a little test ETH, so an empty wallet works.
          </p>
        </div>
      </header>

      <dl className="kv">
        <div>
          <dt>Your MRD</dt>
          <dd>{fmt(mrdBalance)}</dd>
        </div>
        <div>
          <dt>Your test ETH</dt>
          <dd>{ethBalance ? Number(ethBalance.formatted).toLocaleString("en-US", { maximumFractionDigits: 5 }) : "—"}</dd>
        </div>
      </dl>

      <button className="btn btn-primary btn-block" onClick={claimGasless} disabled={tx.busy || waiting || !address}>
        {tx.busy ? "Sending…" : waiting ? `Next claim in ${duration(nextClaimAt - now)}` : "Get 1,000 test MRD · gas included"}
      </button>

      <TxStatus
        tx={tx}
        signingText="Requesting tokens from the faucet…"
        doneText="Tokens received. Next: stake them below."
      />

      {relayFailed && hasGas && !waiting && (
        <button className="btn btn-ghost btn-sm" onClick={claimSelf} disabled={tx.busy}>
          Faucet service busy? Claim directly with your own gas
        </button>
      )}
    </article>
  );
}
