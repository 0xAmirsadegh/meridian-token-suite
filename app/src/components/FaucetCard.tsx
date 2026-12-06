import { useState } from "react";
import { useAccount, useBalance, useReadContracts } from "wagmi";
import { useQueryClient } from "@tanstack/react-query";
import { faucet, token } from "../contracts";
import { duration, fmt } from "../format";
import { useNow } from "../useNow";
import { useTx } from "../useTx";
import { useWrite } from "../useWrite";
import { TxStatus } from "./TxStatus";
import { AddTokenButton } from "./AddTokenButton";

type Hash = `0x${string}`;

export function FaucetCard() {
  const { address } = useAccount();
  const now = Math.floor(useNow(1000) / 1000);
  const tx = useTx();
  const write = useWrite();
  const [relayFailed, setRelayFailed] = useState(false);
  const queryClient = useQueryClient();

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

  async function postClaim() {
    const res = await fetch("/api/claim", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ address }),
    });
    const body = (await res.json().catch(() => ({}))) as { hash?: Hash; error?: string };
    return { res, body };
  }

  // Calls the relayer. A network blip (request never answered) is retried once; if that first
  // request did reach the relayer, the retry sees the on-chain cooldown and we say so plainly.
  async function requestClaim(): Promise<Hash> {
    let result: Awaited<ReturnType<typeof postClaim>>;
    try {
      result = await postClaim();
    } catch {
      await new Promise((r) => setTimeout(r, 1500));
      try {
        result = await postClaim();
      } catch {
        throw new Error("Couldn't reach the faucet service. Check your connection and try again.");
      }
      if (result.res.status === 429) {
        setTimeout(() => queryClient.invalidateQueries(), 4000);
        throw new Error("Your claim is already on its way. Your balance will update in a few seconds.");
      }
    }
    if (!result.res.ok || !result.body.hash) {
      throw new Error(result.body.error ?? `Faucet service unavailable (${result.res.status}).`);
    }
    return result.body.hash;
  }

  async function claimGasless() {
    setRelayFailed(false);
    const hash = await tx.run(requestClaim);
    if (!hash) setRelayFailed(true);
  }

  function claimSelf() {
    tx.run(() => write({ ...faucet, functionName: "claim" }));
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
      <AddTokenButton address={token.address} symbol="MRD" />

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
