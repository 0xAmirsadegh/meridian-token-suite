import { useState } from "react";
import { useAccount, useConnect, useDisconnect, useSwitchChain } from "wagmi";
import { CHAIN_ID } from "../contracts";
import { addressUrl, errorMessage, shortAddress } from "../format";

export function Header() {
  return (
    <header className="header">
      <a className="brand" href="/" aria-label="Meridian home">
        <span className="brand-mark" aria-hidden="true">
          <span />
          <i />
          <span />
          <i />
          <b />
        </span>
        <span className="brand-name">Meridian</span>
      </a>
      <div className="header-right">
        <span className="network-pill">
          <span className="dot" aria-hidden="true" />
          Base Sepolia
        </span>
        <WalletButton />
      </div>
    </header>
  );
}

export function WalletButton() {
  const { address, isConnected, chainId } = useAccount();
  const { connectors, connect, isPending, error } = useConnect();
  const { disconnect } = useDisconnect();
  const { switchChain, isPending: switching } = useSwitchChain();
  const [open, setOpen] = useState(false);

  if (isConnected && address) {
    if (chainId !== CHAIN_ID) {
      return (
        <button className="btn btn-warn" onClick={() => switchChain({ chainId: CHAIN_ID })} disabled={switching}>
          {switching ? "Switching…" : "Switch to Base Sepolia"}
        </button>
      );
    }
    return (
      <div className="account">
        <a className="account-chip" href={addressUrl(address)} target="_blank" rel="noreferrer">
          <span className="dot" aria-hidden="true" />
          {shortAddress(address)}
        </a>
        <button className="btn btn-ghost btn-sm" onClick={() => disconnect()}>
          Disconnect
        </button>
      </div>
    );
  }

  // EIP-6963 discovers each installed wallet; hide the generic fallback when real ones exist.
  const wallets = connectors.length > 1 ? connectors.filter((c) => c.id !== "injected") : connectors;
  const hasBrowserWallet = typeof window !== "undefined" && "ethereum" in window;

  if (wallets.length === 1 && wallets[0].id === "injected" && !hasBrowserWallet) {
    return (
      <a className="btn btn-primary" href="https://metamask.io/download/" target="_blank" rel="noreferrer">
        Install a wallet
      </a>
    );
  }

  if (wallets.length === 1) {
    return (
      <div className="wallet-wrap">
        <button className="btn btn-primary" onClick={() => connect({ connector: wallets[0] })} disabled={isPending}>
          {isPending ? "Connecting…" : "Connect wallet"}
        </button>
        {error && <p className="field-error">{errorMessage(error)}</p>}
      </div>
    );
  }

  return (
    <div className="wallet-wrap">
      <button className="btn btn-primary" onClick={() => setOpen((o) => !o)} aria-expanded={open} disabled={isPending}>
        {isPending ? "Connecting…" : "Connect wallet"}
      </button>
      {open && (
        <div className="wallet-menu" role="menu">
          {wallets.map((connector) => (
            <button
              key={connector.uid}
              className="wallet-option"
              role="menuitem"
              onClick={() => {
                setOpen(false);
                connect({ connector });
              }}
            >
              {connector.icon && <img src={connector.icon} alt="" width={22} height={22} />}
              {connector.name}
            </button>
          ))}
        </div>
      )}
      {error && <p className="field-error">{errorMessage(error)}</p>}
    </div>
  );
}
