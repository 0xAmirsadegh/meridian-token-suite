import { useReadContract, useReadContracts } from "wagmi";
import { ADDRESSES, vesting } from "../contracts";
import { addressUrl, date, fmt } from "../format";
import { useNow } from "../useNow";

type Schedule = {
  beneficiary: `0x${string}`;
  start: bigint;
  cliff: bigint;
  end: bigint;
  revocable: boolean;
  revoked: boolean;
  total: bigint;
  released: bigint;
};

const LABELS: Record<number, string> = {
  0: "Team allocation",
  1: "Advisor allocation",
};

/** Same math as TokenVesting._vestedAmount, computed client-side. */
function vestedAt(s: Schedule, t: number): bigint {
  if (s.revoked) return s.total;
  if (t < Number(s.cliff)) return 0n;
  if (t >= Number(s.end)) return s.total;
  return (s.total * BigInt(t - Number(s.start))) / (s.end - s.start);
}

export function VestingSection() {
  const now = Math.floor(useNow(60_000) / 1000);
  const { data: count } = useReadContract({ ...vesting, functionName: "scheduleCount" });
  const ids = Array.from({ length: Math.min(Number(count ?? 0n), 6) }, (_, i) => i);

  const { data } = useReadContracts({
    contracts: ids.map((id) => ({ ...vesting, functionName: "getSchedule" as const, args: [BigInt(id)] as const })),
    query: { enabled: ids.length > 0 },
  });

  const schedules = (data ?? [])
    .map((r, i) => ({ id: ids[i], s: r.result as Schedule | undefined }))
    .filter((x): x is { id: number; s: Schedule } => !!x.s);

  return (
    <section className="section" aria-labelledby="vesting-title">
      <div className="section-head">
        <h2 id="vesting-title">Vesting schedules</h2>
        <p className="muted">
          Team and advisor tokens unlock on a cliff, then linearly. Everything is read live from{" "}
          <a href={addressUrl(ADDRESSES.vesting)} target="_blank" rel="noreferrer">
            TokenVesting
          </a>
          .
        </p>
      </div>

      <div className="vesting-grid">
        {schedules.length === 0 && <p className="muted">Loading schedules…</p>}
        {schedules.map(({ id, s }) => {
          const start = Number(s.start);
          const end = Number(s.end);
          const span = end - start;
          const cliffPct = ((Number(s.cliff) - start) / span) * 100;
          const nowPct = Math.min(100, Math.max(0, ((now - start) / span) * 100));
          const vested = vestedAt(s, now);
          const vestedPct = s.total > 0n ? Number((vested * 10_000n) / s.total) / 100 : 0;
          const cliffMonths = Math.round((Number(s.cliff) - start) / (30.44 * 86400));
          const totalMonths = Math.round(span / (30.44 * 86400));

          return (
            <article className="card vesting-card" key={id}>
              <div className="vesting-top">
                <h3>{LABELS[id] ?? `Schedule #${id}`}</h3>
                <span className="tag">{s.revoked ? "revoked" : s.revocable ? "revocable" : "non-revocable"}</span>
              </div>
              <p className="vesting-amount">
                {fmt(s.total, 0)} <span>MRD</span>
              </p>
              <p className="muted">
                {cliffMonths}-month cliff · {totalMonths}-month vesting
              </p>

              <div className="timeline" role="img" aria-label={`${vestedPct}% vested`}>
                <div className="timeline-fill" style={{ width: `${(vestedPct / 100) * 100}%` }} />
                <div className="timeline-cliff" style={{ left: `${cliffPct}%` }} title="Cliff" />
                <div className="timeline-now" style={{ left: `${nowPct}%` }} title="Today" />
              </div>
              <div className="timeline-labels">
                <span>{date(start)}</span>
                <span style={{ left: `${cliffPct}%` }} className="timeline-cliff-label">
                  cliff {date(Number(s.cliff))}
                </span>
                <span>{date(end)}</span>
              </div>

              <dl className="kv">
                <div>
                  <dt>Vested</dt>
                  <dd>{vestedPct.toLocaleString("en-US", { maximumFractionDigits: 2 })}%</dd>
                </div>
                <div>
                  <dt>Released</dt>
                  <dd>{fmt(s.released, 0)} MRD</dd>
                </div>
              </dl>
            </article>
          );
        })}
      </div>
    </section>
  );
}
