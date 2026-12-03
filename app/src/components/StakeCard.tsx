import { useEffect, useState } from "react";
import { formatUnits, parseUnits } from "viem";
import { useAccount, useReadContracts, useWriteContract } from "wagmi";
import { ADDRESSES, staking, token } from "../contracts";
import { fmt } from "../format";
import { useTx } from "../useTx";
import { TxStatus } from "./TxStatus";

function parseAmount(value: string): bigint {
  try {
    return value.trim() === "" ? 0n : parseUnits(value.trim(), 18);
  } catch {
    return 0n;
  }
}

export function StakeCard() {
  const { address } = useAccount();
  const { writeContractAsync } = useWriteContract();
  const approveTx = useTx();
  const stakeTx = useTx();
  const [amount, setAmount] = useState("");

  const { data } = useReadContracts({
    contracts: [
      { ...token, functionName: "balanceOf", args: address ? [address] : undefined },
      { ...token, functionName: "allowance", args: address ? [address, ADDRESSES.staking] : undefined },
    ],
    query: { enabled: !!address, refetchInterval: 10_000 },
  });
  const balance = (data?.[0]?.result as bigint | undefined) ?? 0n;
  const allowance = (data?.[1]?.result as bigint | undefined) ?? 0n;

  const value = parseAmount(amount);
  const tooMuch = value > balance;
  const needsApproval = value > 0n && allowance < value;

  useEffect(() => {
    if (stakeTx.done) setAmount("");
  }, [stakeTx.done]);

  function approve() {
    approveTx.run(() => writeContractAsync({ ...token, functionName: "approve", args: [ADDRESSES.staking, value] }));
  }

  function stake() {
    stakeTx.run(() => writeContractAsync({ ...staking, functionName: "stake", args: [value] }));
  }

  const busy = approveTx.busy || stakeTx.busy;

  return (
    <article className="card">
      <header className="card-head">
        <span className="step">2</span>
        <div>
          <h2>Stake MRD</h2>
          <p className="muted">Rewards start streaming the second your stake lands. You can withdraw at any time.</p>
        </div>
      </header>

      <label className="field">
        <span className="field-label">
          Amount <span className="muted">Balance: {fmt(balance)} MRD</span>
        </span>
        <div className="input-row">
          <input
            inputMode="decimal"
            placeholder="0.0"
            value={amount}
            onChange={(e) => setAmount(e.target.value.replace(",", "."))}
            aria-invalid={tooMuch}
          />
          <button type="button" className="btn btn-ghost btn-sm" onClick={() => setAmount(formatUnits(balance, 18))}>
            Max
          </button>
        </div>
        {tooMuch && <span className="field-error">More than your balance.</span>}
      </label>

      {needsApproval ? (
        <button className="btn btn-primary btn-block" onClick={approve} disabled={busy || tooMuch || !address}>
          {approveTx.busy ? "Approving…" : "Approve MRD (exact amount)"}
        </button>
      ) : (
        <button className="btn btn-primary btn-block" onClick={stake} disabled={busy || tooMuch || value === 0n || !address}>
          {stakeTx.busy ? "Staking…" : "Stake"}
        </button>
      )}
      <p className="hint">Two steps: approve exactly this amount, then stake. No unlimited approvals.</p>

      <TxStatus tx={approveTx} doneText="Approved. Now press Stake." />
      <TxStatus tx={stakeTx} doneText="Staked. Watch your rewards grow →" />
    </article>
  );
}
