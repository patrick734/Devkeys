"use client";

import Link from "next/link";
import { useAccount, useReadContract } from "wagmi";
import type { Address } from "viem";
import { IS_LIVE, SITE } from "@/config/site";
import { devkeys, useNames, useTickers } from "@/lib/coins";
import { amount as fmt, short } from "@/lib/format";
import { useNow } from "@/lib/hooks";
import { perDay, useMarkets, useMyKeys, useNewestMarkets, useNextPrices, type Market } from "@/lib/keys";
import { ClaimBox } from "./claim-box";
import { Section } from "./ui";

function Rows({ markets, mine }: { markets: readonly Market[]; mine?: (i: number) => { keys?: bigint; pending?: bigint } }) {
  const now = useNow();
  const tickers = useTickers(markets.map((m) => m.coin));
  const names = useNames(markets.map((m) => m.creator));
  const next = useNextPrices(markets);
  return (
    <div className="divide-y divide-line border-y border-line">
      {markets.map((m, i) => {
        const day = perDay(m, now);
        const me = mine?.(i);
        return (
          <Link
            key={m.coin}
            href={`/coin/${m.coin}`}
            data-market={m.coin}
            className="num grid gap-2 py-3 text-[12.5px] hover:bg-panel-2 sm:grid-cols-[1.2fr_1fr_1fr_1fr] sm:items-center sm:px-2"
          >
            <div>
              <div className="font-semibold text-gold">{tickers(m.coin) ?? short(m.coin)} keys</div>
              <div className="text-[11.5px] text-muted">team {names(m.creator) ?? short(m.creator)}</div>
            </div>
            <div className="text-soft">
              {m.supply} keys · {m.holders} holder{m.holders === 1 ? "" : "s"}
              <div className="text-[11.5px] text-muted">next key {next(i) != null ? `${fmt(next(i)!)} HYPE` : "…"}</div>
            </div>
            <div className="text-soft">
              {day > 0n ? `${fmt(day, 18, 5)} HYPE/day` : "no stream now"}
              <div className="text-[11.5px] text-muted">{fmt(m.rewardsAdded)} HYPE to holders in all</div>
            </div>
            <div className="text-soft sm:text-right">
              {me ? (
                <>
                  you hold {String(me.keys ?? 0n)}
                  <div className="text-[11.5px] text-gold">{me.pending != null ? `${fmt(me.pending, 18, 6)} HYPE to claim` : ""}</div>
                </>
              ) : (
                <>
                  {fmt(m.volume)} HYPE traded
                  <div className="text-[11.5px] text-muted">open →</div>
                </>
              )}
            </div>
          </Link>
        );
      })}
    </div>
  );
}

/** The newest key markets. */
export function MarketList({ index }: { index: string }) {
  const { markets, isLoading, total } = useNewestMarkets(SITE.marketsShown);
  return (
    <Section id="markets" index={index} title="Key markets" right={<span className="num text-[11.5px] text-muted">{total} open</span>}>
      {markets.length ? (
        <Rows markets={markets} />
      ) : (
        <p className="text-[13px] text-muted">
          {!IS_LIVE ? "Markets appear here once Devkeys is live." : isLoading ? "Loading…" : "No key markets yet. If you launched a coin on Montra, open its page to start yours."}
        </p>
      )}
    </Section>
  );
}

/** The connected wallet's keys, with rewards to claim, and its creator earnings. */
export function MyKeys({ index }: { index: string }) {
  const { address } = useAccount();
  const held = useReadContract({ ...devkeys, functionName: "heldBy", args: [address!], query: { enabled: IS_LIVE && !!address, refetchInterval: 12_000 } }).data as
    | readonly Address[]
    | undefined;
  const coins = [...(held ?? [])].reverse();
  const { markets } = useMarkets(coins);
  const mine = useMyKeys(coins);
  return (
    <Section id="mine" index={index} title="My keys">
      {!address ? (
        <p className="text-[13px] text-muted">Connect your wallet to see your keys.</p>
      ) : (
        <div className="grid gap-5 lg:grid-cols-[1fr_320px]">
          {markets.length ? <Rows markets={markets} mine={mine} /> : <p className="text-[13px] text-muted">You haven&apos;t bought any keys yet.</p>}
          <div>
            <span className="label">If you opened a market: your 4% of its key trades</span>
            <div className="mt-3">
              <ClaimBox creator={address} mine />
            </div>
          </div>
        </div>
      )}
    </Section>
  );
}
