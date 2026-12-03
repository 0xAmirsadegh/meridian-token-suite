import { useReadContracts } from "wagmi";
import { ADDRESSES, staking, token } from "../contracts";
import { date, duration, fmt } from "../format";
import { useNow } from "../useNow";

export function Stats() {
  const now = Math.floor(useNow(1000) / 1000);
  const { data, isLoading } = useReadContracts({
    contracts: [
      { ...staking, functionName: "totalStaked" },
      { ...staking, functionName: "rewardRate" },
      { ...staking, functionName: "periodFinish" },
      { ...token, functionName: "balanceOf", args: [ADDRESSES.faucet] },
    ],
    query: { refetchInterval: 10_000 },
  });

  const totalStaked = data?.[0]?.result as bigint | undefined;
  const rewardRate = data?.[1]?.result as bigint | undefined;
  const periodFinish = data?.[2]?.result as bigint | undefined;
  const faucetBalance = data?.[3]?.result as bigint | undefined;

  const finish = periodFinish !== undefined ? Number(periodFinish) : undefined;
  const active = finish !== undefined && finish > now;
  const perDay = rewardRate !== undefined && active ? rewardRate * 86_400n : 0n;

  return (
    <section className="stats" aria-label="Live protocol stats" aria-busy={isLoading}>
      <Stat label="Total staked" value={fmt(totalStaked, 0)} unit="MRD" />
      <Stat label="Rewards streamed / day" value={rewardRate === undefined ? "—" : fmt(perDay, 0)} unit="MRD" />
      <Stat
        label="Reward period"
        value={finish === undefined ? "—" : active ? `ends in ${duration(finish - now)}` : "between periods"}
        unit={finish !== undefined && active ? date(finish) : undefined}
      />
      <Stat label="Faucet balance" value={fmt(faucetBalance, 0)} unit="MRD" />
    </section>
  );
}

function Stat({ label, value, unit }: { label: string; value: string; unit?: string }) {
  return (
    <div className="stat">
      <p className="stat-label">{label}</p>
      <p className="stat-value">{value}</p>
      {unit && <p className="stat-unit">{unit}</p>}
    </div>
  );
}
