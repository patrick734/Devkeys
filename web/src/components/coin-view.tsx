"use client";

import type { Address } from "viem";
import { useAccount, useReadContract } from "wagmi";
import { IS_LIVE } from "@/config/site";
import { devkeys, useCoin, useNames } from "@/lib/coins";
import { explorerAddress } from "@/lib/chain";
import { amount as fmt, short } from "@/lib/format";
import { useNow } from "@/lib/hooks";
import { perDay, useMarkets } from "@/lib/keys";
import { ClaimBox } from "./claim-box";
import { CoinArt } from "./coin-art";
import { HolderBox, ShareBox } from "./keys-boxes";
import { TradeBox } from "./trade-box";
import { Stat } from "./ui";

/** A coin's page: its team's key market (open, buy, sell), holder rewards, and sharing earnings with holders. */
export function CoinView({ coin }: { coin: Address }) {
  const { address } = useAccount();
  const now = useNow();
  const c = useCoin(coin);
  const { markets, refetch } = useMarkets([coin]);
  const m = markets[0];
  const exists = !!m && m.supply > 0;
  const next = useReadContract({ ...devkeys, functionName: "priceAt", args: [BigInt(m?.supply ?? 0)], query: { enabled: IS_LIVE, refetchInterval: 8_000 } }).data as
    | bigint
    | undefined;
  const team = exists ? m.creator : c.creator;
  const teamName = useNames(team ? [team] : [])(team ?? "");
  const isCreator = !!address && !!c.creator && address.toLowerCase() === c.creator.toLowerCase();
  const sym = c.symbol ? `$${c.symbol}` : "this coin";
  return (
    <div className="space-y-4">
      <div className="panel p-4 sm:p-5">
        <div className="flex flex-wrap items-center gap-4">
          <CoinArt src={c.image} symbol={c.symbol} size={72} />
          <div className="min-w-0 flex-1">
            <span className="label">Team keys</span>
            <h1 className="mt-1 break-words text-[24px] font-semibold tracking-tight sm:text-[32px]">
              {c.name ?? "…"} <span className="text-gold">{c.symbol ? `$${c.symbol}` : ""}</span>
            </h1>
            {c.description && <p className="mt-1 line-clamp-2 text-[13.5px] leading-relaxed text-soft">{c.description}</p>}
          </div>
        </div>
        <div className="mt-4 grid grid-cols-2 gap-2.5 sm:grid-cols-4">
          <Stat label="Keys" accent="gold" value={exists ? String(m.supply) : "—"} sub={exists ? `${m.holders} holder${m.holders === 1 ? "" : "s"}` : "no market yet"} />
          <Stat label="Next key" value={next != null ? fmt(next) : "…"} sub="HYPE before fees" />
          <Stat label="To holders" value={exists ? fmt(perDay(m, now), 18, 5) : "—"} sub={exists ? `HYPE/day now · ${fmt(m.rewardsAdded)} in all` : "HYPE/day"} />
          <Stat
            label="Team"
            accent="sea"
            value={team ? (teamName ?? short(team)) : c.loading ? "…" : "none"}
            sub={
              team ? (
                <a href={explorerAddress(team)} target="_blank" rel="noreferrer" className="hover:text-sea">
                  the coin&apos;s creator ↗
                </a>
              ) : (
                "this coin names no creator"
              )
            }
          />
        </div>
      </div>
      <div className="grid gap-4 lg:grid-cols-[1fr_400px]">
        <div className="space-y-4">
          <div className="panel p-4 sm:p-5">
            <span className="label">How {sym} keys work</span>
            <ul className="mt-3 space-y-2 text-[13.5px] leading-relaxed text-soft">
              <li>Each key costs a little more than the one before; selling returns the price of the last key, so early keys are cheaper.</li>
              <li>Every buy and sell pays 8%: 4% to the team, 2% to key holders, 2% to Devkeys. Selling within a day of buying adds a flip fee (up to 4%) for holders.</li>
              <li>Holder rewards, including anything the team shares, stream over 3 days to whoever holds keys, pro rata.</li>
              <li>The team&apos;s first key is locked for good. Only the team can buy in the first 3 minutes, at most 5 keys per buy, and you can sell 30 minutes after buying.</li>
            </ul>
          </div>
          {exists && (
            <div className="panel p-4 sm:p-5">
              <ShareBox coin={coin} isCreator={isCreator} symbol={c.symbol} />
            </div>
          )}
        </div>
        <div className="space-y-4">
          <div className="panel p-4 sm:p-5">
            <TradeBox coin={coin} market={m} isCreator={isCreator} symbol={c.symbol} onDone={refetch} />
          </div>
          {exists && (
            <div className="panel p-4 sm:p-5">
              <span className="label">Your keys</span>
              <div className="mt-3">
                <HolderBox coin={coin} />
              </div>
            </div>
          )}
          {exists && (
            <div className="panel p-4 sm:p-5">
              <span className="label">{isCreator ? "Your 4% of key trades" : "The team's 4% of key trades"}</span>
              <div className="mt-3">
                <ClaimBox creator={m.creator} mine={isCreator} />
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
