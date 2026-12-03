import { useState } from "react";
import { formatUnits, parseUnits } from "viem";
import { useAccount, useReadContracts, useWriteContract } from "wagmi";
import { staking } from "../contracts";
import { fmt } from "../format";
import { useNow } from "../useNow";
import { useTx } from "../useTx";
import { TxStatus } from "./TxStatus";

export function PositionCard() {
  const { address } = useAccount();
  const { writeContractAsync } = useWriteContract();
  const claimTx = useTx();
  const withdrawTx = useTx();
  const nowMs = useNow(100);
  const [amount, setAmount] = useState("");

  const { data, dataUpdatedAt } = useReadContracts({
    contracts: [
      { ...staking, functionName: "balanceOf", args: address ? [address] : undefined },
      { ...staking, functionName: "earned", args: address ? [address] : undefined },
      { ...staking, functionName: "totalStaked" },
      { ...staking, functionName: "rewardRate" },
      { ...staking, functionName: "periodFinish" },
    ],
    query: { enabled: !!address, refetchInterval: 15_000 },
  });

  const staked = (data?.[0]?.result as bigint | undefined) ?? 0n;
  const earned = (data?.[1]?.result as bigint | undefined) ?? 0n;
  const totalStaked = (data?.[2]?.result as bigint | undefined) ?? 0n;
  const rewardRate = (data?.[3]?.result as bigint | undefined) ?? 0n;
  const periodFinishMs = Number((data?.[4]?.result as bigint | undefined) ?? 0n) * 1000;

  // Between refreshes, extrapolate rewards locally with the same formula the contract uses,
  // so the number visibly ticks up every 100 ms.
  const from = Math.min(dataUpdatedAt || nowMs, periodFinishMs);
  const to = Math.min(nowMs, periodFinishMs);
  const elapsedMs = BigInt(Math.max(0, Math.floor(to - from)));
  const live = totalStaked > 0n ? earned + (staked * rewardRate * elapsedMs) / (totalStaked * 1000n) : earned;

  const share = totalStaked > 0n ? Number((staked * 10_000n) / totalStaked) / 100 : 0;
  const perDay = totalStaked > 0n && nowMs < periodFinishMs ? (staked * rewardRate * 86_400n) / totalStaked : 0n;

  let withdrawValue = 0n;
  try {
    withdrawValue = amount.trim() ? parseUnits(amount.trim(), 18) : 0n;
  } catch {
    withdrawValue = 0n;
  }
  const tooMuch = withdrawValue > staked;

  function claim() {
    claimTx.run(() => writeContractAsync({ ...staking, functionName: "getReward" }));
  }

  function withdraw() {
    withdrawTx.run(() => writeContractAsync({ ...staking, functionName: "withdraw", args: [withdrawValue] }));
  }

  function exit() {
    withdrawTx.run(() => writeContractAsync({ ...staking, functionName: "exit" }));
  }

  return (
    <article className="card card-accent">
      <header className="card-head">
        <span className="step">3</span>
        <div>
          <h2>Your position</h2>
          <p className="muted">Rewards are shared pro rata, second by second, among everyone staking.</p>
        </div>
      </header>

      <div className="earned">
        <p className="earned-label">Rewards earned</p>
        <p className="earned-value">
          {Number(formatUnits(live, 18)).toLocaleString("en-US", { minimumFractionDigits: 4, maximumFractionDigits: 4 })}
          <span> MRD</span>
        </p>
        <p className="muted">{staked > 0n ? `≈ ${fmt(perDay)} MRD / day at the current rate` : "Stake to start earning."}</p>
      </div>

      <dl className="kv">
        <div>
          <dt>Staked</dt>
          <dd>{fmt(staked)} MRD</dd>
        </div>
        <div>
          <dt>Pool share</dt>
          <dd>{share.toLocaleString("en-US", { maximumFractionDigits: 2 })}%</dd>
        </div>
      </dl>

      <button className="btn btn-primary btn-block" onClick={claim} disabled={claimTx.busy || earned === 0n}>
        {claimTx.busy ? "Claiming…" : "Claim rewards"}
      </button>
      <TxStatus tx={claimTx} doneText="Rewards sent to your wallet." />

      <div className="divider" />

      <label className="field">
        <span className="field-label">Withdraw</span>
        <div className="input-row">
          <input
            inputMode="decimal"
            placeholder="0.0"
            value={amount}
            onChange={(e) => setAmount(e.target.value.replace(",", "."))}
            aria-invalid={tooMuch}
          />
          <button type="button" className="btn btn-ghost btn-sm" onClick={() => setAmount(formatUnits(staked, 18))}>
            Max
          </button>
        </div>
        {tooMuch && <span className="field-error">More than you have staked.</span>}
      </label>
      <div className="btn-row">
        <button className="btn btn-ghost" onClick={withdraw} disabled={withdrawTx.busy || tooMuch || withdrawValue === 0n}>
          Withdraw
        </button>
        <button className="btn btn-ghost" onClick={exit} disabled={withdrawTx.busy || staked === 0n}>
          Withdraw all + claim
        </button>
      </div>
      <TxStatus tx={withdrawTx} doneText="Withdrawn." />
    </article>
  );
}
