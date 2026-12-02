"use client";

import { useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import { parseEther, type Address } from "viem";
import { useAccount, usePublicClient, useReadContract, useWriteContract } from "wagmi";
import { ELYSIUM, IS_LIVE, SITE } from "@/config/site";
import { devkeys } from "@/lib/coins";
import { explorerTx } from "@/lib/chain";
import { amount as fmt } from "@/lib/format";
import { confirmed, explain, useReadyWallet } from "@/lib/hooks";

type Msg = { text: string; tx?: string } | null;

function useSend() {
  const qc = useQueryClient();
  const pc = usePublicClient({ chainId: ELYSIUM.id });
  const { ensure } = useReadyWallet();
  const { writeContractAsync } = useWriteContract();
  const [busy, setBusy] = useState<string | null>(null);
  const [msg, setMsg] = useState<Msg>(null);
  const run = async (write: (w: typeof writeContractAsync) => Promise<`0x${string}`>, done: string) => {
    setMsg(null);
    try {
      setBusy("Preparing…");
      await ensure();
      setBusy("Confirm in your wallet…");
      const hash = await write(writeContractAsync);
      setBusy("Confirming…");
      await confirmed(pc!, hash);
      setMsg({ text: done, tx: hash });
      await qc.invalidateQueries();
      return true;
    } catch (e) {
      setMsg({ text: explain(e) });
      return false;
    } finally {
      setBusy(null);
    }
  };
  return { busy, msg, run };
}

function Note({ msg }: { msg: Msg }) {
  if (!msg) return null;
  return (
    <p className="num text-[12px] text-soft">
      {msg.text}{" "}
      {msg.tx && (
        <a href={explorerTx(msg.tx)} target="_blank" rel="noreferrer" className="text-sea hover:underline">
          tx ↗
        </a>
      )}
    </p>
  );
}

/** The connected wallet's keys in a market and the holder rewards it can claim. */
export function HolderBox({ coin }: { coin: Address }) {
  const { address } = useAccount();
  const q = { enabled: IS_LIVE && !!address, refetchInterval: 8_000 };
  const bal = (useReadContract({ ...devkeys, functionName: "balanceOf", args: [coin, address!], query: q }).data as bigint | undefined) ?? 0n;
  const pending = (useReadContract({ ...devkeys, functionName: "pendingRewards", args: [coin, address!], query: q }).data as bigint | undefined) ?? 0n;
  const { busy, msg, run } = useSend();
  if (!address) return <p className="text-[13px] text-muted">Connect your wallet to see your keys and rewards.</p>;
  return (
    <div className="space-y-2">
      <div className="num flex items-baseline justify-between text-[13px]">
        <span className="text-muted">Your keys</span>
        <b className="text-[18px] text-text">{String(bal)}</b>
      </div>
      <div className="num flex items-baseline justify-between text-[13px]">
        <span className="text-muted">Rewards to claim</span>
        <b className="text-[18px] text-gold">{fmt(pending, 18, 6)} HYPE</b>
      </div>
      <button
        onClick={() => void run((w) => w({ ...devkeys, functionName: "claimRewards", args: [coin] }), `Claimed ${fmt(pending, 18, 6)} HYPE.`)}
        disabled={!!busy || pending === 0n}
        className="btn btn-gold h-10 w-full"
      >
        {busy ?? "Claim rewards"}
      </button>
      <Note msg={msg} />
      <p className="text-[11px] leading-relaxed text-dim">Rewards stream to holders over 3 days, so they keep growing while you hold. You earn only while you hold keys.</p>
    </div>
  );
}

/** Adds HYPE to a market's holder rewards: how a creator shares swap-fee earnings with key holders. Anyone may. */
export function ShareBox({ coin, isCreator, symbol }: { coin: Address; isCreator: boolean; symbol?: string }) {
  const [v, setV] = useState<string>(SITE.shareAmounts[0]);
  const { busy, msg, run } = useSend();
  let value = 0n;
  try {
    value = v ? parseEther(v) : 0n;
  } catch {
    value = 0n;
  }
  return (
    <div className="space-y-2">
      <span className="label">{isCreator ? "Share earnings with your key holders" : "Add to holder rewards"}</span>
      <p className="text-[12.5px] leading-relaxed text-soft">
        {isCreator
          ? `Send HYPE (for example what ${symbol ? `$${symbol}` : "your coin"} earns you on Swapline, Limits or Drip) and it streams to your key holders over 3 days, pro rata.`
          : "Anyone can add HYPE here; it streams to this market's key holders over 3 days, pro rata."}
      </p>
      <div className="flex gap-2">
        <input
          value={v}
          onChange={(e) => setV(e.target.value.replace(/[^0-9.]/g, ""))}
          inputMode="decimal"
          aria-label="share amount"
          className="num h-10 min-w-0 flex-1 border border-line bg-panel-2 px-3 text-[14px] outline-none focus:border-gold/60"
        />
        <button
          onClick={() => void run((w) => w({ ...devkeys, functionName: "addRewards", args: [coin], value }), `Added ${v} HYPE; it streams to holders over 3 days.`)}
          disabled={!IS_LIVE || !!busy || value === 0n}
          className="btn btn-gold h-10 px-4"
        >
          {busy ?? "Share"}
        </button>
      </div>
      <div className="flex flex-wrap gap-1.5">
        {SITE.shareAmounts.map((a) => (
          <button key={a} onClick={() => setV(a)} className={`chip ${v === a ? "border-gold/60 text-gold" : "text-muted"}`}>
            {a} HYPE
          </button>
        ))}
      </div>
      <Note msg={msg} />
    </div>
  );
}
