import { formatUnits } from "viem";
import { EXPLORER } from "./contracts";

/** Format an 18-decimal token amount for display. */
export function fmt(value: bigint | undefined, maxDecimals = 2): string {
  if (value === undefined) return "—";
  const n = Number(formatUnits(value, 18));
  return n.toLocaleString("en-US", { maximumFractionDigits: maxDecimals });
}

export function shortAddress(address: string): string {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

export function addressUrl(address: string): string {
  return `${EXPLORER}/address/${address}`;
}

export function txUrl(hash: string): string {
  return `${EXPLORER}/tx/${hash}`;
}

export function nowSeconds(): number {
  return Math.floor(Date.now() / 1000);
}

/** "3d 4h", "5h 12m", "42s" */
export function duration(seconds: number): string {
  if (seconds <= 0) return "now";
  const d = Math.floor(seconds / 86400);
  const h = Math.floor((seconds % 86400) / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  if (d > 0) return `${d}d ${h}h`;
  if (h > 0) return `${h}h ${m}m`;
  if (m > 0) return `${m}m`;
  return `${seconds}s`;
}

export function date(seconds: number): string {
  return new Date(seconds * 1000).toLocaleDateString("en-US", { year: "numeric", month: "short", day: "numeric" });
}

/** Turn wallet / RPC errors into one readable line. */
export function errorMessage(error: unknown): string {
  if (!error) return "";
  const e = error as { shortMessage?: string; message?: string };
  const msg = e.shortMessage ?? e.message ?? String(error);
  if (/user rejected|denied/i.test(msg)) return "Transaction cancelled in wallet.";
  if (/timeout|timed out|failed to fetch|http request failed|rpc request failed|rate limit|429|upgrade to paid/i.test(msg)) {
    return "The network is busy right now. Please try again in a few seconds.";
  }
  return msg.split("\n")[0];
}
