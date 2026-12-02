"use client";

import type { Address } from "viem";
import { useAccount, useReadContract, useReadContracts } from "wagmi";
import { IS_LIVE } from "@/config/site";
import { devkeys } from "./coins";

export type Market = {
  coin: Address;
  creator: Address;
  createdAt: number;
  supply: number;
  holders: number;
  periodFinish: number;
  rewardRate: bigint;
  volume: bigint;
  rewardsAdded: bigint;
};

const toMarket = (coin: Address, x: unknown): Market => {
  const m = x as Record<string, unknown>;
  return {
    coin,
    creator: m.creator as Address,
    createdAt: Number(m.createdAt),
    supply: Number(m.supply),
    holders: Number(m.holders),
    periodFinish: Number(m.periodFinish),
    rewardRate: m.rewardRate as bigint,
    volume: m.volume as bigint,
    rewardsAdded: m.rewardsAdded as bigint,
  };
};

/** Markets for a list of coins (a coin with no market comes back with supply 0). */
export function useMarkets(coins: readonly Address[]) {
  const q = useReadContract({ ...devkeys, functionName: "getMarkets", args: [coins as Address[]], query: { enabled: IS_LIVE && coins.length > 0, refetchInterval: 12_000 } });
  const markets = ((q.data as unknown[] | undefined) ?? []).map((x, i) => toMarket(coins[i], x));
  return { markets, refetch: q.refetch, isLoading: q.isLoading && coins.length > 0 };
}

/** The newest `n` markets, newest first. */
export function useNewestMarkets(n: number) {
  const count = useReadContract({ ...devkeys, functionName: "coinsCount", query: { enabled: IS_LIVE, refetchInterval: 12_000 } }).data as bigint | undefined;
  const c = Number(count ?? 0n);
  const start = Math.max(0, c - n);
  const page = useReadContract({ ...devkeys, functionName: "coinsPage", args: [BigInt(start), BigInt(n)], query: { enabled: IS_LIVE && c > 0, refetchInterval: 12_000 } }).data as
    | readonly Address[]
    | undefined;
  const coins = [...(page ?? [])].reverse();
  return { ...useMarkets(coins), total: c };
}

/** Prices of the next key and of selling one, plus each coin's next-key price for a list of markets. */
export function useNextPrices(markets: readonly Market[]) {
  const q = useReadContracts({
    allowFailure: true,
    contracts: markets.map((m) => ({ ...devkeys, functionName: "priceAt" as const, args: [BigInt(m.supply)] })),
    query: { enabled: IS_LIVE && markets.length > 0, refetchInterval: 12_000 },
  });
  return (i: number) => q.data?.[i]?.result as bigint | undefined;
}

/** The connected wallet's keys and pending rewards in each of `coins`. */
export function useMyKeys(coins: readonly Address[]) {
  const { address } = useAccount();
  const q = useReadContracts({
    allowFailure: true,
    contracts: coins.flatMap((coin) => [
      { ...devkeys, functionName: "balanceOf" as const, args: [coin, address!] },
      { ...devkeys, functionName: "pendingRewards" as const, args: [coin, address!] },
    ]),
    query: { enabled: IS_LIVE && !!address && coins.length > 0, refetchInterval: 10_000 },
  });
  return (i: number) => ({ keys: q.data?.[2 * i]?.result as bigint | undefined, pending: q.data?.[2 * i + 1]?.result as bigint | undefined });
}

/** HYPE per day streaming to a market's holders right now. */
export const perDay = (m: Market, now: number) => (now < m.periodFinish ? (m.rewardRate * 86_400n) / 10n ** 18n : 0n);
