"use client";

import { useQueryClient } from "@tanstack/react-query";
import { useState } from "react";
import type { Address } from "viem";
import { useAccount, usePublicClient, useReadContract, useWriteContract } from "wagmi";
import { ELYSIUM, IS_LIVE, SITE } from "@/config/site";
import { devkeys } from "@/lib/coins";
import { explorerTx } from "@/lib/chain";
import { amount as fmt } from "@/lib/format";
import { confirmed, explain, useNow, useReadyWallet } from "@/lib/hooks";
import type { Market } from "@/lib/keys";

const when = (t: number, now: number) => {
  const s = t - now;
  if (s <= 0) return "now";
  if (s < 3600) return `in ${Math.ceil(s / 60)}m`;
  return `in ${Math.floor(s / 3600)}h ${Math.floor((s % 3600) / 60)}m`;
};

/** Open a coin's key market (its creator only), or buy and sell its keys. */
export function TradeBox({ coin, market, isCreator, symbol, onDone }: { coin: Address; market?: Market; isCreator: boolean; symbol?: string; onDone?: () => unknown }) {
  const qc = useQueryClient();
  const pc = usePublicClient({ chainId: ELYSIUM.id });
  const { address } = useAccount();
  const { ensure } = useReadyWallet();
  const { writeContractAsync } = useWriteContract();
  const now = useNow();
  const [tab, setTab] = useState<"buy" | "sell">("buy");
  const [n, setN] = useState(1);
  const [busy, setBusy] = useState<string | null>(null);
  const [msg, setMsg] = useState<{ text: string; tx?: string } | null>(null);
  const q = { enabled: IS_LIVE, refetchInterval: 8_000 };
  const exists = !!market && market.supply > 0;
  const amount = BigInt(n);
  const maxBuy = Number((useReadContract({ ...devkeys, functionName: "maxBuy", args: [coin], query: q }).data as bigint | undefined) ?? 1n);
  const bal = Number(
    (useReadContract({ ...devkeys, functionName: "balanceOf", args: [coin, address!], query: { ...q, enabled: IS_LIVE && !!address } }).data as bigint | undefined) ?? 0n,
  );
  const sellable = isCreator ? Math.max(0, bal - 1) : bal;
  const cost = useReadContract({ ...devkeys, functionName: "getBuyPriceAfterFee", args: [coin, amount], query: q }).data as bigint | undefined;
  const proceeds = useReadContract({ ...devkeys, functionName: "getSellPriceAfterFee", args: [coin, address!, amount], query: { ...q, enabled: IS_LIVE && !!address && exists } })
    .data as bigint | undefined;
  const flip = Number(
    (useReadContract({ ...devkeys, functionName: "flipFeeBps", args: [coin, address!], query: { ...q, enabled: IS_LIVE && !!address } }).data as bigint | undefined) ?? 0n,
  );
  const sellableAt = Number(
    (useReadContract({ ...devkeys, functionName: "sellableAt", args: [coin, address!], query: { ...q, enabled: IS_LIVE && !!address } }).data as bigint | undefined) ?? 0n,
  );
  const publicFrom = Number(
    (useReadContract({ ...devkeys, functionName: "publicFrom", args: [coin], query: { enabled: IS_LIVE && !!market && market.supply > 0 } }).data as bigint | undefined) ?? 0n,
  );
  const creatorOnly = exists && !isCreator && now < publicFrom;
  const max = tab === "buy" ? maxBuy : Math.max(1, sellable);
  const cooling = tab === "sell" && sellableAt > now;

  const send = async (fn: "open" | "buy" | "sell") => {
    setMsg(null);
    try {
      setBusy("Preparing…");
      await ensure();
      setBusy("Confirm in your wallet…");
      let hash: `0x${string}`;
      if (fn === "open") hash = await writeContractAsync({ ...devkeys, functionName: "open", args: [coin], value: cost });
      else if (fn === "buy") hash = await writeContractAsync({ ...devkeys, functionName: "buy", args: [coin, amount], value: cost });
      else hash = await writeContractAsync({ ...devkeys, functionName: "sell", args: [coin, amount, ((proceeds ?? 0n) * BigInt(100 - SITE.sellSlippage)) / 100n] });
      setBusy("Confirming…");
      await confirmed(pc!, hash);
      setMsg({
        text:
          fn === "open"
            ? "Your key market is open, with key 1 locked in your wallet. For 3 minutes only you can buy."
            : fn === "buy"
              ? `Bought ${n} key${n > 1 ? "s" : ""}.`
              : `Sold ${n} key${n > 1 ? "s" : ""}.`,
        tx: hash,
      });
      setN(1);
      await Promise.all([qc.invalidateQueries(), onDone?.()]);
    } catch (e) {
      setMsg({ text: explain(e) });
    } finally {
      setBusy(null);
    }
  };

  const note = msg && (
    <p className="num text-[12.5px] text-soft">
      {msg.text}{" "}
      {msg.tx && (
        <a href={explorerTx(msg.tx)} target="_blank" rel="noreferrer" className="text-sea hover:underline">
          tx ↗
        </a>
      )}
    </p>
  );

  if (!exists)
    return (
      <div className="space-y-3">
        <span className="label">Key market</span>
        {isCreator ? (
          <>
            <p className="text-[13px] leading-relaxed text-soft">
              You launched {symbol ? `$${symbol}` : "this coin"}, so you can open its key market. You buy key 1 (it stays locked in your wallet) and earn 4% of every key trade
              after that.
            </p>
            <div className="num flex justify-between border border-line bg-panel-2 px-3.5 py-3 text-[12.5px]">
              <span className="text-muted">Key 1, with fees</span>
              <b className="text-gold">{cost != null ? `${fmt(cost)} HYPE` : "…"}</b>
            </div>
            <button onClick={() => void send("open")} disabled={!IS_LIVE || !!busy || cost == null} className="btn btn-gold h-12 w-full">
              {busy ?? (!IS_LIVE ? "Opens at launch" : "Open my key market")}
            </button>
          </>
        ) : (
          <p className="text-[13px] leading-relaxed text-muted">
            No key market yet. Only the wallet that launched {symbol ? `$${symbol}` : "this coin"} can open one, so every market here is the real team&apos;s.
          </p>
        )}
        {note}
      </div>
    );

  return (
    <div className="space-y-3">
      <div className="grid grid-cols-2 gap-1.5">
        {(["buy", "sell"] as const).map((t) => (
          <button key={t} onClick={() => (setTab(t), setN(1), setMsg(null))} className={`btn h-10 ${tab === t ? (t === "buy" ? "btn-gold" : "btn-sea !bg-sea/15") : ""}`}>
            {t === "buy" ? "Buy keys" : "Sell keys"}
          </button>
        ))}
      </div>
      <div className="flex items-center justify-between">
        <span className="label">Keys</span>
        <span className="num text-[11px] text-muted">
          you hold {bal}
          {isCreator && bal > 0 ? " (1 locked)" : ""}
        </span>
      </div>
      <div className="flex items-center gap-2">
        <button onClick={() => setN(Math.max(1, n - 1))} className="btn h-11 w-11 px-0" aria-label="fewer">
          −
        </button>
        <div className="num flex h-11 flex-1 items-center justify-center border border-line bg-panel-2 text-[17px]" data-testid="count">
          {n}
        </div>
        <button onClick={() => setN(Math.min(max, n + 1))} className="btn h-11 w-11 px-0" aria-label="more">
          +
        </button>
      </div>
      <p className="num text-[11px] text-dim">
        {tab === "buy" ? `Up to ${maxBuy} per buy right now (5 at most, and never more than 10% of supply).` : `You can sell ${sellable}.`}
      </p>
      <div className="num border border-line bg-panel-2 px-3.5 py-3 text-[12.5px] leading-relaxed">
        {tab === "buy" ? (
          <div className="flex justify-between">
            <span className="text-muted">Cost with 8% fees</span>
            <b className="text-gold">{cost != null ? `${fmt(cost)} HYPE` : "…"}</b>
          </div>
        ) : (
          <>
            <div className="flex justify-between">
              <span className="text-muted">You get, after fees</span>
              <b className="text-gold">{sellable === 0 ? "—" : proceeds != null ? `${fmt(proceeds)} HYPE` : "…"}</b>
            </div>
            {flip > 0 && (
              <div className="flex justify-between">
                <span className="text-muted">Includes a flip fee</span>
                <span className="text-amber">{(flip / 100).toFixed(2)}% (bought under 24h ago)</span>
              </div>
            )}
          </>
        )}
        <div className="mt-1 text-[11px] text-dim">Fees: 4% to the creator, 2% to key holders, 2% to Devkeys.</div>
      </div>
      {creatorOnly && <p className="num text-[11.5px] text-amber">Just opened: only the creator can buy until {when(publicFrom, now)}.</p>}
      {cooling && <p className="num text-[11.5px] text-amber">You can sell {when(sellableAt, now)} (30 minutes after your last buy).</p>}
      {tab === "buy" ? (
        <button onClick={() => void send("buy")} disabled={!IS_LIVE || !!busy || cost == null || creatorOnly} className="btn btn-gold h-12 w-full">
          {busy ?? `Buy ${n} key${n > 1 ? "s" : ""}`}
        </button>
      ) : (
        <button onClick={() => void send("sell")} disabled={!IS_LIVE || !!busy || sellable < n || cooling || proceeds == null} className="btn btn-sea h-12 w-full !bg-sea/15">
          {busy ?? `Sell ${n} key${n > 1 ? "s" : ""}`}
        </button>
      )}
      {note}
    </div>
  );
}
